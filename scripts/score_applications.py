import numpy as np
import pandas as pd


def score_applications(features, bundle):
    feature_cols = list(bundle["feature_cols"])
    X = features.loc[:, feature_cols].copy()

    for column, dtype in bundle["category_dtypes"].items():
        X[column] = X[column].astype(dtype)

    probabilities = bundle["model"].predict_proba(
        X,
        num_iteration=bundle["best_iteration"],
    )[:, 1]

    if not np.isfinite(probabilities).all() or not np.all(
        (probabilities >= 0) & (probabilities <= 1)
    ):
        raise ValueError("Model returned invalid probabilities.")

    return pd.Series(probabilities, index=X.index, name="lightgbm_raw")
