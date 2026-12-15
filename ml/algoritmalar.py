from __future__ import annotations

import numpy as np
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import AdaBoostClassifier, ExtraTreesClassifier
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OrdinalEncoder
from sklearn.tree import DecisionTreeClassifier
from lightgbm import LGBMClassifier
from xgboost import XGBClassifier

from ortak import BINARY_COLS, CATEGORICAL_COLS, NUMERIC_COLS

SEED = 42


def sirali_on_isleme() -> ColumnTransformer:
    return ColumnTransformer([
        ("sayi", "passthrough", NUMERIC_COLS + BINARY_COLS),
        ("kat", OrdinalEncoder(handle_unknown="use_encoded_value", unknown_value=-1,
                               encoded_missing_value=-1), CATEGORICAL_COLS),
    ])


def pozitif_orani(y: np.ndarray) -> float:
    pos = float(np.sum(y == 1))
    return float(np.sum(y == 0)) / max(pos, 1.0)


def lightgbm_model(y: np.ndarray | None = None) -> Pipeline:
    clf = LGBMClassifier(n_estimators=600, learning_rate=0.05, num_leaves=31, min_child_samples=40,
                         subsample=0.8, subsample_freq=1, colsample_bytree=0.8, reg_lambda=1.0,
                         class_weight="balanced", random_state=SEED, verbose=-1, n_jobs=-1)
    return Pipeline([("on_isleme", sirali_on_isleme()), ("model", clf)])


def xgboost_model(y: np.ndarray | None = None) -> Pipeline:
    spw = pozitif_orani(y) if y is not None else 1.0
    clf = XGBClassifier(n_estimators=600, learning_rate=0.05, max_depth=6, min_child_weight=5,
                        subsample=0.8, colsample_bytree=0.8, reg_lambda=1.0,
                        scale_pos_weight=round(spw, 4), eval_metric="aucpr", tree_method="hist",
                        random_state=SEED, n_jobs=-1)
    return Pipeline([("on_isleme", sirali_on_isleme()), ("model", clf)])


def adaboost_model(y: np.ndarray | None = None) -> Pipeline:
    taban = DecisionTreeClassifier(max_depth=2, class_weight="balanced", random_state=SEED)
    clf = AdaBoostClassifier(estimator=taban, n_estimators=300, learning_rate=0.1, random_state=SEED)
    return Pipeline([("on_isleme", sirali_on_isleme()), ("model", clf)])


def karar_agaci_model(y: np.ndarray | None = None) -> Pipeline:
    clf = DecisionTreeClassifier(max_depth=10, min_samples_leaf=20, class_weight="balanced",
                                 random_state=SEED)
    return Pipeline([("on_isleme", sirali_on_isleme()), ("model", clf)])


def extra_trees_model(y: np.ndarray | None = None) -> Pipeline:
    clf = ExtraTreesClassifier(n_estimators=300, min_samples_leaf=5, max_features="sqrt",
                               class_weight="balanced_subsample", n_jobs=-1, random_state=SEED)
    return Pipeline([("on_isleme", sirali_on_isleme()), ("model", clf)])


EK_MODELLER = {
    "lightgbm": ("LGBMClassifier", lightgbm_model),
    "xgboost": ("XGBClassifier", xgboost_model),
    "adaboost": ("AdaBoostClassifier", adaboost_model),
    "karar_agaci": ("DecisionTreeClassifier", karar_agaci_model),
    "extra_trees": ("ExtraTreesClassifier", extra_trees_model),
}
