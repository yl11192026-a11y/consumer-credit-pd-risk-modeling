import argparse
import hashlib
import json
from pathlib import Path

import joblib
import pandas as pd

from evaluate_approval_policy import evaluate_policy
from score_applications import score_applications


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--split", required=True, choices=["validation", "test"])
    split = parser.parse_args().split

    root = Path(__file__).resolve().parents[1]
    data = root / "data" / "processed"
    policy_path = root / "reports" / "day10" / "frozen_approval_policy.json"
    policy = json.loads(policy_path.read_text(encoding="utf-8"))
    model_path = root / policy["model_file"]

    if hashlib.sha256(model_path.read_bytes()).hexdigest() != policy["model_sha256"]:
        raise ValueError("Frozen model fingerprint mismatch.")
    bundle = joblib.load(model_path)

    splits = pd.read_csv(data / "day5_split_ids.csv", usecols=["SK_ID_CURR", "split"])
    if splits["SK_ID_CURR"].isna().any() or not splits["SK_ID_CURR"].is_unique:
        raise ValueError("Split file contains missing or duplicate application IDs.")
    ids = pd.Index(splits.loc[splits["split"].eq(split), "SK_ID_CURR"])
    if ids.empty:
        raise ValueError(f"No application IDs found for {split}.")

    columns = list(dict.fromkeys(["SK_ID_CURR", "TARGET", "AMT_CREDIT", *bundle["feature_cols"]]))
    frame = pd.read_parquet(
        data / "application_features_day4.parquet",
        columns=columns,
        filters=[("SK_ID_CURR", "in", ids.tolist())],
    ).set_index("SK_ID_CURR")

    if not frame.index.is_unique or not frame.index.sort_values().equals(ids.sort_values()):
        raise ValueError(f"Feature rows do not match the fixed {split} IDs.")

    frame["lightgbm_raw"] = score_applications(frame, bundle)
    metrics = evaluate_policy(frame, "lightgbm_raw", policy)
    print(json.dumps(metrics.to_dict(), allow_nan=False))


if __name__ == "__main__":
    main()
