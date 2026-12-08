-- Day 2: Historical feature aggregation
-- Run with the project root as the working directory.

CREATE OR REPLACE VIEW application_train AS
    SELECT *
    FROM read_csv_auto('data/raw/application_train.csv');

CREATE OR REPLACE VIEW bureau AS
    SELECT *
    FROM read_csv_auto('data/raw/bureau.csv');

CREATE OR REPLACE VIEW previous_application AS
    SELECT *
    FROM read_csv_auto('data/raw/previous_application.csv');

CREATE OR REPLACE VIEW bureau_agg AS

WITH eligible_bureau AS (
    SELECT *
    FROM bureau
    WHERE DAYS_CREDIT <= 0
      AND DAYS_CREDIT_UPDATE <= 0
)

SELECT
    SK_ID_CURR,

    COUNT(*) AS BUREAU_LOAN_COUNT,

    COUNT(*) FILTER (
        WHERE CREDIT_ACTIVE = 'Active'
    ) AS BUREAU_ACTIVE_COUNT,

    COUNT(*) FILTER (
        WHERE CREDIT_DAY_OVERDUE > 0
    ) AS BUREAU_CURRENT_OVERDUE_COUNT,

    COUNT(*) FILTER (
        WHERE CREDIT_CURRENCY = 'currency 1'
    ) AS BUREAU_CURR1_LOAN_COUNT,

    COUNT(*) FILTER (
        WHERE CREDIT_CURRENCY <> 'currency 1'
    ) AS BUREAU_OTHER_CURRENCY_LOAN_COUNT,

    COUNT(AMT_CREDIT_SUM_DEBT) FILTER (
        WHERE CREDIT_CURRENCY = 'currency 1'
    ) AS BUREAU_CURR1_DEBT_KNOWN_COUNT,

    COUNT(*) FILTER (
        WHERE CREDIT_CURRENCY = 'currency 1'
          AND AMT_CREDIT_SUM_DEBT IS NULL
    ) AS BUREAU_CURR1_DEBT_MISSING_COUNT,

    SUM(AMT_CREDIT_SUM_DEBT) FILTER (
        WHERE CREDIT_CURRENCY = 'currency 1'
    ) AS BUREAU_CURR1_KNOWN_DEBT_SUM,

    1.0 * COUNT(*) FILTER (
        WHERE CREDIT_CURRENCY = 'currency 1'
          AND AMT_CREDIT_SUM_DEBT IS NULL
    ) / NULLIF(
        COUNT(*) FILTER (
            WHERE CREDIT_CURRENCY = 'currency 1'
        ),
        0
    ) AS BUREAU_CURR1_DEBT_MISSING_RATE,

    MAX(DAYS_CREDIT) AS BUREAU_LAST_CREDIT_DAYS

FROM eligible_bureau
GROUP BY SK_ID_CURR;

CREATE OR REPLACE VIEW prev_app_agg AS

WITH eligible_previous AS (
    SELECT
        SK_ID_CURR,
        SK_ID_PREV,
        NAME_CONTRACT_STATUS,
        DAYS_DECISION
    FROM previous_application
    WHERE DAYS_DECISION <= 0
),

ranked_previous AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY SK_ID_CURR
            ORDER BY
                DAYS_DECISION DESC,
                SK_ID_PREV DESC
        ) AS recency_rank
    FROM eligible_previous
)

SELECT
    SK_ID_CURR,

    COUNT(*) AS PREV_APP_COUNT,

    COUNT(*) FILTER (
        WHERE NAME_CONTRACT_STATUS = 'Approved'
    ) AS PREV_APPROVED_COUNT,

    COUNT(*) FILTER (
        WHERE NAME_CONTRACT_STATUS = 'Refused'
    ) AS PREV_REFUSED_COUNT,

    1.0 * COUNT(*) FILTER (
        WHERE NAME_CONTRACT_STATUS = 'Refused'
    ) / COUNT(*) AS PREV_REFUSED_RATE_ALL_APPS,

    MAX(DAYS_DECISION) AS LAST_PREV_DECISION_DAYS,

    MAX(
        CASE
            WHEN recency_rank = 1
                THEN NAME_CONTRACT_STATUS
        END
    ) AS LAST_PREV_STATUS,

    MAX(
        CASE
            WHEN recency_rank = 1
             AND NAME_CONTRACT_STATUS = 'Refused'
                THEN 1
            ELSE 0
        END
    ) AS LAST_PREV_REFUSED_FLAG

FROM ranked_previous
GROUP BY SK_ID_CURR;

CREATE OR REPLACE VIEW application_features_day2 AS

SELECT
    a.*,

    CASE
        WHEN b.SK_ID_CURR IS NULL THEN 0
        ELSE 1
    END AS HAS_ELIGIBLE_BUREAU_HISTORY,

    COALESCE(b.BUREAU_LOAN_COUNT, 0)
        AS BUREAU_LOAN_COUNT,
    COALESCE(b.BUREAU_ACTIVE_COUNT, 0)
        AS BUREAU_ACTIVE_COUNT,
    COALESCE(b.BUREAU_CURRENT_OVERDUE_COUNT, 0)
        AS BUREAU_CURRENT_OVERDUE_COUNT,
    COALESCE(b.BUREAU_CURR1_LOAN_COUNT, 0)
        AS BUREAU_CURR1_LOAN_COUNT,
    COALESCE(b.BUREAU_OTHER_CURRENCY_LOAN_COUNT, 0)
        AS BUREAU_OTHER_CURRENCY_LOAN_COUNT,
    COALESCE(b.BUREAU_CURR1_DEBT_KNOWN_COUNT, 0)
        AS BUREAU_CURR1_DEBT_KNOWN_COUNT,
    COALESCE(b.BUREAU_CURR1_DEBT_MISSING_COUNT, 0)
        AS BUREAU_CURR1_DEBT_MISSING_COUNT,

    b.BUREAU_CURR1_KNOWN_DEBT_SUM,
    b.BUREAU_CURR1_DEBT_MISSING_RATE,
    b.BUREAU_LAST_CREDIT_DAYS,

    CASE
        WHEN p.SK_ID_CURR IS NULL THEN 0
        ELSE 1
    END AS HAS_ELIGIBLE_PREV_APP_HISTORY,

    COALESCE(p.PREV_APP_COUNT, 0)
        AS PREV_APP_COUNT,
    COALESCE(p.PREV_APPROVED_COUNT, 0)
        AS PREV_APPROVED_COUNT,
    COALESCE(p.PREV_REFUSED_COUNT, 0)
        AS PREV_REFUSED_COUNT,

    p.PREV_REFUSED_RATE_ALL_APPS,
    p.LAST_PREV_DECISION_DAYS,
    p.LAST_PREV_STATUS,
    p.LAST_PREV_REFUSED_FLAG

FROM application_train AS a

LEFT JOIN bureau_agg AS b
    ON a.SK_ID_CURR = b.SK_ID_CURR

LEFT JOIN prev_app_agg AS p
    ON a.SK_ID_CURR = p.SK_ID_CURR;
