# Day 1 Data Audit

## Confirmed Findings

- The application table contains 307,511 rows with unique, nonmissing IDs.
- TARGET has 24,825 positive cases, representing 8.0729% of applications.
- Bureau and previous-application primary keys are unique and nonmissing.
- DAYS_EMPLOYED = 365243 occurs in 55,374 records and should be treated as a placeholder.
- Maximum reported income is 117,000,000; no income records have been removed.
- Bureau debt amounts are missing in 257,669 records; missing debt is not assumed to be zero.
- The installment candidate key consists of application ID, previous-loan ID, schedule version, and installment number.
- Within each candidate group, due dates and due amounts are consistent.
- There are 640,905 multirow candidate groups, representing approximately 4.95% of groups.
- Payment dates and payment amounts are jointly missing in 2,905 records.
- Sampled multirow groups support the presence of split payments.
- There are 89,897 cross-version loan-number groups.
- Among cross-version groups, 89,872 have different due amounts and 303 have different due dates.

## Working Rules

- Preserve the original CSV files.
- Flag employment placeholders and replace their numerical values with missing values in derived data.
- Fit imputation and any clipping thresholds using training data only.
- Preserve missing payment information until its interpretation is established.
- Treat the four-field key as a version-specific grouping key.

## Open Questions

- Determine how overlapping schedule versions should be handled.
- Determine whether matching payments across versions represent repeated records.
- Do not automatically sum across versions or retain only the highest version.
- Verify application-date availability before constructing historical features.
