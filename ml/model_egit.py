"""
Adım 10 - ML modellerini eğitir, karşılaştırır ve sonuçları veritabanına yazar.

  1) dbo.vw_MLFeatures -> train / test (SURVEY_RECORD.DataSplit'e göre)
  2) 3 model: Lojistik Regresyon (taban), Random Forest, Histogram Gradient Boosting
     - Sınıflar dengesiz (~%6 pozitif): class_weight='balanced'
     - Karar eşiği: train'in %20'lik doğrulama parçasında F1'i en yüksek yapan değer;
       ardından model train'in tamamıyla yeniden eğitilir. Test kümesi eşik seçiminde kullanılmaz.
  3) Veritabanına yazılanlar (her model için tek transaction):
       ML_MODEL      model adı, algoritma, hiperparametreler + eşik (JSON)
       MODEL_METRIC  train ve test için roc_auc, pr_auc, f1, precision, recall, accuracy, balanced_acc
       PREDICTION    test kümesindeki her kayıt için olasılık ve etiket
     Aynı adlı model varsa önce silinir (metrik ve tahminleri CASCADE ile gider).
  4) ml/modeller/<ad>.joblib dosyaları ve reports/ml_model_raporu.md

Ön koşul : ETL tamamlanmış ve database/10_ml_nesneleri.sql çalışmış olmalı.
Çalıştırma (proje kök dizininden):
    python ml/model_egit.py
    python ml/model_egit.py --modeller lojistik_regresyon      # yalnızca bir model
    python ml/model_egit.py --train-tahminleri                  # train tahminlerini de PREDICTION'a yazar
"""

from __future__ import annotations

import argparse
import json
import time
from datetime import datetime

import joblib
import numpy as np
import pandas as pd
import sklearn
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import HistGradientBoostingClassifier, RandomForestClassifier
from sklearn.inspection import permutation_importance
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (accuracy_score, average_precision_score, balanced_accuracy_score,
                             confusion_matrix, f1_score, precision_recall_curve, precision_score,
                             recall_score, roc_auc_score)
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import FunctionTransformer, OneHotEncoder, OrdinalEncoder, StandardScaler

from ortak import (BINARY_COLS, CATEGORICAL_COLS, DEFAULT_DATABASE, DEFAULT_SERVER, FEATURE_COLS,
                   MODEL_DIR, MONEY_COLS, NUMERIC_COLS, REPORT_PATH, TARGET, baglan,
                   ozellikleri_oku)
from algoritmalar import EK_MODELLER

SEED = 42
OTHER_NUMERIC = [c for c in NUMERIC_COLS if c not in MONEY_COLS]


# --------------------------------------------------------------------------- modeller
def lojistik_regresyon(y: np.ndarray | None = None) -> Pipeline:
    pre = ColumnTransformer([
        ("para", Pipeline([("log", FunctionTransformer(np.log1p, feature_names_out="one-to-one")),
                           ("olcek", StandardScaler())]), MONEY_COLS),
        ("sayi", StandardScaler(), OTHER_NUMERIC),
        ("ikili", "passthrough", BINARY_COLS),
        ("kat", OneHotEncoder(handle_unknown="ignore", min_frequency=20), CATEGORICAL_COLS),
    ])
    clf = LogisticRegression(C=1.0, class_weight="balanced", max_iter=3000, random_state=SEED)
    return Pipeline([("on_isleme", pre), ("model", clf)])


def random_forest(y: np.ndarray | None = None) -> Pipeline:
    pre = ColumnTransformer([
        ("sayi", "passthrough", NUMERIC_COLS + BINARY_COLS),
        ("kat", OneHotEncoder(handle_unknown="ignore", min_frequency=20), CATEGORICAL_COLS),
    ])
    clf = RandomForestClassifier(n_estimators=200, min_samples_leaf=5, max_features="sqrt",
                                 class_weight="balanced_subsample", n_jobs=-1, random_state=SEED)
    return Pipeline([("on_isleme", pre), ("model", clf)])


def hist_gradient_boosting(y: np.ndarray | None = None) -> Pipeline:
    n_num = len(NUMERIC_COLS) + len(BINARY_COLS)
    pre = ColumnTransformer([
        ("sayi", "passthrough", NUMERIC_COLS + BINARY_COLS),
        ("kat", OrdinalEncoder(handle_unknown="use_encoded_value", unknown_value=-1,
                               encoded_missing_value=-1), CATEGORICAL_COLS),
    ])
    cat_mask = [False] * n_num + [True] * len(CATEGORICAL_COLS)
    clf = HistGradientBoostingClassifier(learning_rate=0.08, max_iter=500, max_leaf_nodes=31,
                                         min_samples_leaf=40, l2_regularization=1.0,
                                         categorical_features=cat_mask, class_weight="balanced",
                                         early_stopping=True, validation_fraction=0.1,
                                         n_iter_no_change=30, random_state=SEED)
    return Pipeline([("on_isleme", pre), ("model", clf)])


MODELLER = {
    # ad: (algoritma, pipeline fabrikası)
    "lojistik_regresyon": ("LogisticRegression", lojistik_regresyon),
    "random_forest": ("RandomForestClassifier", random_forest),
    "hist_gradient_boosting": ("HistGradientBoostingClassifier", hist_gradient_boosting),
}
MODELLER.update(EK_MODELLER)


# --------------------------------------------------------------------------- yardımcılar
def en_iyi_esik(y: np.ndarray, p: np.ndarray) -> float:
    """F1'i en yüksek yapan olasılık eşiği."""
    prec, rec, thr = precision_recall_curve(y, p)
    f1 = 2 * prec * rec / np.clip(prec + rec, 1e-12, None)
    return float(thr[np.argmax(f1[:-1])])


def metrikler(y: np.ndarray, p: np.ndarray, esik: float) -> dict[str, float]:
    yhat = (p >= esik).astype(int)
    return {
        "roc_auc": roc_auc_score(y, p),
        "pr_auc": average_precision_score(y, p),
        "f1": f1_score(y, yhat),
        "precision": precision_score(y, yhat, zero_division=0),
        "recall": recall_score(y, yhat),
        "accuracy": accuracy_score(y, yhat),
        "balanced_acc": balanced_accuracy_score(y, yhat),
    }


def hiperparametreler(pipe: Pipeline, esik: float, n_train: int) -> str:
    params = {k: v for k, v in pipe.named_steps["model"].get_params().items()
              if isinstance(v, (int, float, str, bool, type(None)))}
    return json.dumps({
        "model": params,
        "threshold": round(esik, 4),
        "threshold_method": "max F1, train icinden %20 dogrulama",
        "features": len(FEATURE_COLS),
        "n_train": n_train,
        "source_view": "dbo.vw_MLFeatures",
        "sklearn": sklearn.__version__,
    }, ensure_ascii=False)


def veritabanina_yaz(server: str, database: str, ad: str, algoritma: str, hp: str,
                     metrik: dict[str, dict[str, float]], tahminler: pd.DataFrame) -> int:
    conn = baglan(server, database, autocommit=False)
    cur = conn.cursor()
    try:
        cur.execute("DELETE FROM dbo.ML_MODEL WHERE ModelName = ?", ad)
        cur.execute("INSERT INTO dbo.ML_MODEL (ModelName, Algorithm, Hyperparameters) "
                    "OUTPUT INSERTED.ModelID VALUES (?, ?, ?)", ad, algoritma, hp)
        model_id = int(cur.fetchone()[0])

        cur.executemany(
            "INSERT INTO dbo.MODEL_METRIC (ModelID, DataSplit, MetricName, MetricValue) VALUES (?, ?, ?, ?)",
            [(model_id, split, k, round(float(v), 4)) for split, d in metrik.items() for k, v in d.items()])

        cur.fast_executemany = True
        rows = list(zip([model_id] * len(tahminler),
                        tahminler["RecordID"].astype(int).tolist(),
                        tahminler["olasilik"].round(4).astype(float).tolist(),
                        tahminler["etiket"].astype(int).tolist()))
        for i in range(0, len(rows), 50_000):
            cur.executemany("INSERT INTO dbo.PREDICTION (ModelID, RecordID, PredictedProbability, "
                            "PredictedLabel) VALUES (?, ?, ?, ?)", rows[i:i + 50_000])
        conn.commit()
        return model_id
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def onem_tablosu(pipe: Pipeline, X: pd.DataFrame, y: np.ndarray) -> pd.DataFrame:
    """Permütasyon önemi (PR-AUC düşüşü), orijinal sütunlar üzerinde."""
    Xs, _, ys, _ = train_test_split(X, y, train_size=min(30_000, len(X) - 1), stratify=y,
                                    random_state=SEED)
    r = permutation_importance(pipe, Xs, ys, scoring="average_precision", n_repeats=3,
                               random_state=SEED, n_jobs=1)
    return (pd.DataFrame({"ozellik": X.columns, "onem": r.importances_mean, "std": r.importances_std})
            .sort_values("onem", ascending=False).reset_index(drop=True))


# --------------------------------------------------------------------------- rapor
def rapor_yaz(sonuclar: list[dict], onem: pd.DataFrame | None, en_iyi: str,
              n_train: int, n_test: int, pos_train: float, pos_test: float) -> None:
    L = ["# ML Model Raporu (Adım 10)", "",
         f"_Otomatik üretildi: `python ml/model_egit.py` · {datetime.now():%Y-%m-%d %H:%M}_", "",
         "## Veri", "",
         "| | Kayıt | 50K üstü oranı |", "|---|---|---|",
         f"| train | {n_train:,} | {pos_train:.2%} |", f"| test | {n_test:,} | {pos_test:.2%} |", "",
         f"Kaynak: `dbo.vw_MLFeatures` · {len(FEATURE_COLS)} özellik "
         f"({len(NUMERIC_COLS)} sayısal, {len(BINARY_COLS)} ikili türetilmiş, {len(CATEGORICAL_COLS)} kategorik). "
         "`InstanceWeight`, `SurveyYear` ve MIGRATION sütunları modele girmez.", "",
         "## Test kümesi sonuçları", "",
         "| Model | ModelID | ROC-AUC | PR-AUC | F1 | Precision | Recall | Accuracy | Bal. Acc. | Eşik | Süre (sn) |",
         "|---|---|---|---|---|---|---|---|---|---|---|"]
    for s in sonuclar:
        m = s["metrik"]["test"]
        L.append(f"| {s['ad']} | {s['model_id']} | {m['roc_auc']:.4f} | {m['pr_auc']:.4f} | {m['f1']:.4f} | "
                 f"{m['precision']:.4f} | {m['recall']:.4f} | {m['accuracy']:.4f} | {m['balanced_acc']:.4f} | "
                 f"{s['esik']:.3f} | {s['sure']:.0f} |")
    L += ["", "## Train ve test karşılaştırması (aşırı öğrenme kontrolü)", "",
          "| Model | Train ROC-AUC | Test ROC-AUC | Train PR-AUC | Test PR-AUC | Train F1 | Test F1 |",
          "|---|---|---|---|---|---|---|"]
    for s in sonuclar:
        tr, te = s["metrik"]["train"], s["metrik"]["test"]
        L.append(f"| {s['ad']} | {tr['roc_auc']:.4f} | {te['roc_auc']:.4f} | {tr['pr_auc']:.4f} | "
                 f"{te['pr_auc']:.4f} | {tr['f1']:.4f} | {te['f1']:.4f} |")
    L += ["", "## Karışıklık matrisleri (test)", "",
          "| Model | TP | FP | TN | FN |", "|---|---|---|---|---|"]
    for s in sonuclar:
        tn, fp, fn, tp = s["cm"]
        L.append(f"| {s['ad']} | {tp:,} | {fp:,} | {tn:,} | {fn:,} |")
    L += ["", f"Aynı matris veritabanından: `EXEC dbo.sp_ConfusionMatrix @ModelID = <id>;`", ""]
    if onem is not None:
        L += [f"## Özellik önemi – {en_iyi}", "",
              "Permütasyon önemi: özelliğin değerleri karıştırıldığında test PR-AUC'sindeki ortalama düşüş "
              "(30.000 kayıtlık örneklem, 3 tekrar).", "",
              "| # | Özellik | PR-AUC düşüşü | Std |", "|---|---|---|---|"]
        for i, r in onem.head(15).iterrows():
            L.append(f"| {i + 1} | `{r['ozellik']}` | {r['onem']:.4f} | {r['std']:.4f} |")
        L.append("")
    L += ["## Notlar", "",
          "- Sınıflar dengesiz olduğu için accuracy tek başına anlamlı değildir: her kişiye \"50K altı\" "
          f"diyen model bile test'te {1 - pos_test:.2%} accuracy alır. Karşılaştırma PR-AUC ve F1 ile yapılır.",
          "- Karar eşiği test kümesine bakılmadan, train içinden ayrılan doğrulama parçasında seçildi.",
          "- Sonuçlar veritabanında: `SELECT * FROM dbo.vw_ModelComparison ORDER BY DataSplit, pr_auc DESC;`",
          ""]
    REPORT_PATH.write_text("\n".join(L), encoding="utf-8")


# --------------------------------------------------------------------------- main
def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--server", default=DEFAULT_SERVER)
    ap.add_argument("--database", default=DEFAULT_DATABASE)
    ap.add_argument("--modeller", nargs="+", choices=list(MODELLER), default=list(MODELLER))
    ap.add_argument("--train-tahminleri", action="store_true",
                    help="train kümesinin tahminlerini de PREDICTION tablosuna yaz")
    args = ap.parse_args()

    t0 = time.time()
    print(">> vw_MLFeatures okunuyor ...")
    with baglan(args.server, args.database) as conn:
        df = ozellikleri_oku(conn)
    train, test = df[df.DataSplit == "train"], df[df.DataSplit == "test"]
    Xtr, ytr = train[FEATURE_COLS], train[TARGET].to_numpy()
    Xte, yte = test[FEATURE_COLS], test[TARGET].to_numpy()
    print(f"   train {len(train):,} (%{ytr.mean() * 100:.2f} pozitif) | test {len(test):,} "
          f"(%{yte.mean() * 100:.2f} pozitif) | {len(FEATURE_COLS)} özellik  [{time.time() - t0:.0f} sn]")

    # Eşik seçimi için train içinden doğrulama parçası
    Xfit, Xval, yfit, yval = train_test_split(Xtr, ytr, test_size=0.2, stratify=ytr, random_state=SEED)

    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    sonuclar, pipes = [], {}
    for ad in args.modeller:
        algoritma, fabrika = MODELLER[ad]
        t = time.time()
        print(f"\n>> {ad}")

        pipe = fabrika(yfit).fit(Xfit, yfit)
        esik = en_iyi_esik(yval, pipe.predict_proba(Xval)[:, 1])
        print(f"   eşik (doğrulama, max F1): {esik:.3f}")

        pipe = fabrika(ytr).fit(Xtr, ytr)
        p_tr = pipe.predict_proba(Xtr)[:, 1]
        p_te = pipe.predict_proba(Xte)[:, 1]
        metrik = {"train": metrikler(ytr, p_tr, esik), "test": metrikler(yte, p_te, esik)}
        sure = time.time() - t
        m = metrik["test"]
        print(f"   test: ROC-AUC {m['roc_auc']:.4f} | PR-AUC {m['pr_auc']:.4f} | F1 {m['f1']:.4f} | "
              f"P {m['precision']:.4f} | R {m['recall']:.4f}  [{sure:.0f} sn]")

        tahmin = pd.DataFrame({"RecordID": test["RecordID"].to_numpy(), "olasilik": p_te,
                               "etiket": (p_te >= esik).astype(int)})
        if args.train_tahminleri:
            tahmin = pd.concat([tahmin, pd.DataFrame({
                "RecordID": train["RecordID"].to_numpy(), "olasilik": p_tr,
                "etiket": (p_tr >= esik).astype(int)})], ignore_index=True)

        model_id = veritabanina_yaz(args.server, args.database, ad, algoritma,
                                    hiperparametreler(pipe, esik, len(train)), metrik, tahmin)
        print(f"   veritabanı: ModelID={model_id}, {len(metrik) * len(m)} metrik, {len(tahmin):,} tahmin")

        joblib.dump({"pipeline": pipe, "threshold": esik, "features": FEATURE_COLS, "model_name": ad,
                     "model_id": model_id, "algorithm": algoritma, "trained_at": datetime.now().isoformat()},
                    MODEL_DIR / f"{ad}.joblib")

        pipes[ad] = pipe
        sonuclar.append({"ad": ad, "model_id": model_id, "esik": esik, "metrik": metrik, "sure": sure,
                         "cm": confusion_matrix(yte, (p_te >= esik).astype(int)).ravel()})

    en_iyi = max(sonuclar, key=lambda s: s["metrik"]["test"]["pr_auc"])["ad"]
    print(f"\n>> En iyi model (test PR-AUC): {en_iyi} - permütasyon önemi hesaplanıyor ...")
    onem = onem_tablosu(pipes[en_iyi], Xte, yte)
    print(onem.head(10).to_string(index=False))

    rapor_yaz(sonuclar, onem, en_iyi, len(train), len(test), ytr.mean(), yte.mean())
    print(f"\n>> Rapor: {REPORT_PATH.relative_to(MODEL_DIR.parents[1])}  |  toplam {time.time() - t0:.0f} sn")


if __name__ == "__main__":
    main()