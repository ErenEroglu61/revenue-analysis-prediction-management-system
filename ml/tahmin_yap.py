"""
Kayıtlı bir modelle (ml/modeller/<ad>.joblib) tahmin yapar ve PREDICTION tablosuna yazar.

Kayıtlar dbo.vw_MLFeatures'tan okunur. Bir model aynı kaydı yalnızca bir kez tahmin edebildiği için
(UNIQUE ModelID, RecordID) var olan tahmin güncellenir, olmayan eklenir (MERGE).

Çalıştırma (proje kök dizininden):
    python ml/tahmin_yap.py --model hist_gradient_boosting --kayitlar 5 17 42
    python ml/tahmin_yap.py --model random_forest --split train
    python ml/tahmin_yap.py --model lojistik_regresyon --kayitlar 5 17 --yazma   # yalnızca ekrana yazar
"""

from __future__ import annotations

import argparse
import sys

import joblib
import pandas as pd

from ortak import DEFAULT_DATABASE, DEFAULT_SERVER, MODEL_DIR, TARGET, baglan, ozellikleri_oku


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--server", default=DEFAULT_SERVER)
    ap.add_argument("--database", default=DEFAULT_DATABASE)
    ap.add_argument("--model", required=True, help="model adı (ml/modeller/<ad>.joblib)")
    hedef = ap.add_mutually_exclusive_group(required=True)
    hedef.add_argument("--kayitlar", nargs="+", type=int, help="RecordID listesi")
    hedef.add_argument("--split", choices=["train", "test"], help="bir kümenin tamamı")
    ap.add_argument("--yazma", action="store_true", help="veritabanına yazma, yalnızca göster")
    args = ap.parse_args()

    yol = MODEL_DIR / f"{args.model}.joblib"
    if not yol.exists():
        sys.exit(f"{yol} yok. Önce çalıştırın: python ml/model_egit.py")
    paket = joblib.load(yol)

    conn = baglan(args.server, args.database, autocommit=False)
    cur = conn.cursor()
    row = cur.execute("SELECT ModelID FROM dbo.ML_MODEL WHERE ModelName = ?", args.model).fetchone()
    if row is None:
        sys.exit(f"'{args.model}' ML_MODEL tablosunda yok (silinmiş olabilir). Modeli yeniden eğitin.")
    model_id = int(row[0])

    if args.kayitlar:
        ph = ", ".join("?" * len(args.kayitlar))
        df = ozellikleri_oku(conn, f"WHERE RecordID IN ({ph})", tuple(args.kayitlar))
        eksik = sorted(set(args.kayitlar) - set(df["RecordID"]))
        if eksik:
            print(f"Uyarı: bulunamayan RecordID'ler: {eksik}")
    else:
        df = ozellikleri_oku(conn, "WHERE DataSplit = ?", (args.split,))
    if df.empty:
        sys.exit("Tahmin edilecek kayıt yok.")

    olasilik = paket["pipeline"].predict_proba(df[paket["features"]])[:, 1]
    sonuc = pd.DataFrame({"RecordID": df["RecordID"], "Olasilik": olasilik.round(4),
                          "Tahmin": (olasilik >= paket["threshold"]).astype(int),
                          "Gercek": df[TARGET]})
    print(f"Model: {args.model} (ModelID={model_id}, eşik={paket['threshold']:.3f}) | {len(sonuc):,} kayıt")
    print(sonuc.head(20).to_string(index=False))
    if len(sonuc) > 20:
        print(f"... doğruluk: {(sonuc.Tahmin == sonuc.Gercek).mean():.4f}")

    if args.yazma:
        conn.close()
        return

    # Olasılık FLOAT olarak gönderilir, DECIMAL(5,4)'e MERGE içinde çevrilir
    # (fast_executemany küçük float'ları bilimsel gösterimle gönderip DECIMAL'e çeviremiyor)
    cur.execute("CREATE TABLE #yeni (RecordID INT PRIMARY KEY, Olasilik FLOAT, Etiket BIT)")
    cur.fast_executemany = True
    cur.executemany("INSERT INTO #yeni VALUES (?, ?, ?)",
                    list(zip(sonuc.RecordID.astype(int).tolist(), sonuc.Olasilik.astype(float).tolist(),
                             sonuc.Tahmin.astype(int).tolist())))
    cur.execute("""
        MERGE dbo.PREDICTION AS t
        USING (SELECT RecordID, CAST(Olasilik AS DECIMAL(5,4)) AS Olasilik, Etiket FROM #yeni) AS s ON t.ModelID = ? AND t.RecordID = s.RecordID
        WHEN MATCHED THEN UPDATE SET PredictedProbability = s.Olasilik, PredictedLabel = s.Etiket,
                                     PredictedAt = SYSDATETIME()
        WHEN NOT MATCHED THEN INSERT (ModelID, RecordID, PredictedProbability, PredictedLabel)
                              VALUES (?, s.RecordID, s.Olasilik, s.Etiket);
    """, model_id, model_id)
    n = cur.rowcount
    conn.commit()
    conn.close()
    print(f"PREDICTION: {n:,} satır eklendi/güncellendi.")


if __name__ == "__main__":
    main()
