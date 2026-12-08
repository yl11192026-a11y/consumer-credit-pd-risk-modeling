-- Run from the project root in one DuckDB session.
CREATE OR REPLACE TEMP VIEW installments AS
SELECT * FROM read_csv_auto('data/raw/installments_payments.csv');

CREATE OR REPLACE TEMP VIEW application_day2 AS
SELECT * FROM read_parquet('data/processed/application_features_day2.parquet');

CREATE OR REPLACE TEMP TABLE installment_settlement AS
WITH payments AS (
    SELECT
        SK_ID_CURR,
        SK_ID_PREV,
        NUM_INSTALMENT_NUMBER,
        NUM_INSTALMENT_VERSION,
        DAYS_INSTALMENT AS due_day,
        CAST(AMT_INSTALMENT AS DECIMAL(18, 6)) AS due_amount,
        DAYS_ENTRY_PAYMENT AS pay_day,
        CASE WHEN DAYS_ENTRY_PAYMENT < 0
             THEN CAST(AMT_PAYMENT AS DECIMAL(18, 6))
        END AS paid_amount
    FROM installments
    WHERE DAYS_INSTALMENT < 0
),
running AS (
    SELECT
        *,
        SUM(paid_amount) OVER (
            PARTITION BY SK_ID_CURR, SK_ID_PREV,
                         NUM_INSTALMENT_NUMBER, NUM_INSTALMENT_VERSION
            ORDER BY pay_day NULLS LAST
            RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_paid
    FROM payments
),
periods AS (
    SELECT
        SK_ID_CURR,
        SK_ID_PREV,
        NUM_INSTALMENT_NUMBER,
        MIN(due_day) AS due_day,
        MIN(due_amount) AS due_amount,
        SUM(paid_amount) AS recorded_paid,
        MIN(pay_day) FILTER (
            WHERE pay_day < 0
              AND due_amount > 0
              AND cumulative_paid >= due_amount
        ) AS first_settled_day
    FROM running
    GROUP BY SK_ID_CURR, SK_ID_PREV, NUM_INSTALMENT_NUMBER
    HAVING MIN(NUM_INSTALMENT_VERSION) = MAX(NUM_INSTALMENT_VERSION)
)
SELECT
    *,
    CASE
        WHEN due_amount <= 0 THEN 'nonpositive_due'
        WHEN recorded_paid IS NULL THEN 'payment_unknown'
        WHEN first_settled_day IS NULL THEN 'below_due_at_cutoff'
        WHEN first_settled_day <= due_day THEN 'settled_on_time'
        ELSE 'settled_late'
    END AS settlement_status
FROM periods;

CREATE OR REPLACE TEMP TABLE installment_agg AS
WITH counts AS (
    SELECT
        SK_ID_CURR,
        COUNT(*) AS INST_SINGLE_VERSION_COUNT,
        COUNT(*) FILTER (
            WHERE settlement_status = 'settled_on_time'
        ) AS INST_SETTLED_ON_TIME_COUNT,
        COUNT(*) FILTER (
            WHERE settlement_status = 'settled_late'
        ) AS INST_SETTLED_LATE_COUNT,
        COUNT(*) FILTER (
            WHERE settlement_status = 'below_due_at_cutoff'
        ) AS INST_BELOW_DUE_COUNT,
        COUNT(*) FILTER (
            WHERE settlement_status = 'payment_unknown'
        ) AS INST_PAYMENT_UNKNOWN_COUNT,
        COUNT(*) FILTER (
            WHERE settlement_status = 'nonpositive_due'
        ) AS INST_NONPOSITIVE_DUE_COUNT,
        MAX(first_settled_day - due_day) FILTER (
            WHERE settlement_status = 'settled_late'
        ) AS INST_MAX_DAYS_LATE_AMONG_LATE,
        MAX(-1 - due_day) FILTER (
            WHERE settlement_status = 'below_due_at_cutoff'
        ) AS INST_MAX_DAYS_PAST_DUE_AT_DAY_MINUS_1
    FROM installment_settlement
    GROUP BY SK_ID_CURR
)
SELECT
    *,
    1.0 * INST_SETTLED_LATE_COUNT
        / NULLIF(INST_SETTLED_ON_TIME_COUNT + INST_SETTLED_LATE_COUNT, 0)
        AS INST_LATE_RATE_AMONG_SETTLED
FROM counts;

CREATE OR REPLACE TEMP TABLE installment_multi_agg AS
WITH multi_version_periods AS (
    SELECT SK_ID_CURR, SK_ID_PREV, NUM_INSTALMENT_NUMBER
    FROM installments
    WHERE DAYS_INSTALMENT < 0
    GROUP BY SK_ID_CURR, SK_ID_PREV, NUM_INSTALMENT_NUMBER
    HAVING MIN(NUM_INSTALMENT_VERSION) <> MAX(NUM_INSTALMENT_VERSION)
)
SELECT SK_ID_CURR, COUNT(*) AS INST_MULTI_VERSION_COUNT
FROM multi_version_periods
GROUP BY SK_ID_CURR;

CREATE OR REPLACE TEMP VIEW application_features_day3 AS
SELECT
    a.*,
    CASE
        WHEN s.SK_ID_CURR IS NOT NULL AND m.SK_ID_CURR IS NOT NULL THEN 'mixed'
        WHEN s.SK_ID_CURR IS NOT NULL THEN 'single_only'
        WHEN m.SK_ID_CURR IS NOT NULL THEN 'multi_only'
        ELSE 'no_history'
    END AS INST_HISTORY_SCOPE,
    COALESCE(m.INST_MULTI_VERSION_COUNT, 0) AS INST_MULTI_VERSION_COUNT,
    COALESCE(s.INST_SINGLE_VERSION_COUNT, 0) AS INST_SINGLE_VERSION_COUNT,
    COALESCE(s.INST_SETTLED_ON_TIME_COUNT, 0) AS INST_SETTLED_ON_TIME_COUNT,
    COALESCE(s.INST_SETTLED_LATE_COUNT, 0) AS INST_SETTLED_LATE_COUNT,
    COALESCE(s.INST_BELOW_DUE_COUNT, 0) AS INST_BELOW_DUE_COUNT,
    COALESCE(s.INST_PAYMENT_UNKNOWN_COUNT, 0) AS INST_PAYMENT_UNKNOWN_COUNT,
    COALESCE(s.INST_NONPOSITIVE_DUE_COUNT, 0) AS INST_NONPOSITIVE_DUE_COUNT,
    s.INST_LATE_RATE_AMONG_SETTLED,
    s.INST_MAX_DAYS_LATE_AMONG_LATE,
    s.INST_MAX_DAYS_PAST_DUE_AT_DAY_MINUS_1
FROM application_day2 AS a
LEFT JOIN installment_agg AS s ON a.SK_ID_CURR = s.SK_ID_CURR
LEFT JOIN installment_multi_agg AS m ON a.SK_ID_CURR = m.SK_ID_CURR;
