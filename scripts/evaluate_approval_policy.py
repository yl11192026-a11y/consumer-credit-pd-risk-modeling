"""Evaluate a frozen credit approval policy on scored applications."""

import numpy as np
import pandas as pd


def evaluate_policy(frame, pd_col, policy):
    pd_values = frame[pd_col]
    credit = frame["AMT_CREDIT"]
    target = frame["TARGET"]

    if not pd_values.between(0, 1).all():
        raise ValueError("Missing or invalid probabilities.")
    if credit.isna().any() or not credit.gt(0).all():
        raise ValueError("Missing or nonpositive credit amounts.")
    if not target.isin([0, 1]).all():
        raise ValueError("Missing or invalid targets.")

    approved = pd_values.le(policy["cutoff_probability"])
    if not approved.any():
        raise ValueError("No approved applications at the frozen cutoff.")

    approved_credit = credit.loc[approved]
    approved_events = target.loc[approved]
    expected_loss = (
        approved_credit * pd_values.loc[approved] * policy["assumed_lgd"]
    ).sum()

    return pd.Series({
        "approved_count": int(approved.sum()),
        "approval_rate_pct": 100 * approved.mean(),
        "exposure_retained_pct": 100 * approved_credit.sum() / credit.sum(),
        "observed_events": int(approved_events.sum()),
        "observed_event_rate_pct": 100 * approved_events.mean(),
        "expected_loss_rate_pct": 100 * expected_loss / approved_credit.sum(),
    })
