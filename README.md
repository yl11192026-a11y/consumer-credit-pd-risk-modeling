# Home Credit | Consumer credit risk and approval policy

Can a lender approve a similar number of applications while selecting a portfolio with fewer repayment difficulties? On **46,127 held-out applications**, a frozen LightGBM rule approved **184 more applications** than a logistic regression baseline. The selected portfolio contained **45 fewer observed repayment events**, and its event rate fell from **4.35% to 4.19%**.

![Holdout results showing approval decisions and calibration by risk decile](powerbi/holdout_test.png)

## Holdout results

Both policies scored the same applications. An event is a historical record with `TARGET = 1`. The cutoff is inclusive and applies to the model's predicted probability of an event (PD).

| Test metric | Logistic regression · PD ≤ 10.00% | LightGBM · PD ≤ 9.60% |
| --- | ---: | ---: |
| Approved applications | 34,053 | 34,237 |
| Approval rate | 73.82% | 74.22% |
| Share of credit exposure retained | 76.58% | 76.73% |
| Observed events among approvals | 1,480 | 1,435 |
| Event rate among approvals | 4.3462% | 4.1914% |
| ROC AUC across all test applications | 0.75052 | 0.76389 |
| KS across all test applications | 37.97% | 40.64% |
| Brier score across all test applications | 0.06814 | 0.06723 |

The policies agreed on 31,984 approvals. Of the applications approved by only one policy, LightGBM selected 2,253 with 205 events and logistic regression selected 2,069 with 250 events. Those two groups account for the full difference in observed events.

## Data granularity and installment reconciliation

The Home Credit Default Risk dataset contains 307,511 labeled applications, including 24,825 events. DuckDB SQL joined credit bureau, previous application and installment histories at the application level. The final feature table retained one row per application ID.

A scheduled installment can have multiple payment transactions. Counting each transaction as an installment would distort the late-payment rate. The SQL grouped records by application, previous loan and installment number, recorded the amount due once, and accumulated payments by date. Settlement occurred on the first day cumulative payments covered the amount due. For example, a small early payment followed by a final payment two days after the due date produced one installment settled two days late.

Only installments due and payments recorded before the current application entered the settlement calculation. Installments with multiple schedule versions were tracked separately. The late-payment feature used settled single-version installments as its denominator. On a fixed sample of 5,000 validation applications, it ranked **seventh of 32 features** by mean absolute SHAP contribution. The three external scores ranked highest.

## Model selection and calibration

A fixed stratified split reserved 215,257 applications for training, 46,127 for validation and 46,127 for the final test. Within training, separate subsets supported model fitting, early stopping and calibration. Validation compared raw LightGBM probabilities with Platt and isotonic calibration. Raw LightGBM gave the lowest weighted mean absolute decile gap (0.2830 percentage points) and was retained at iteration 518.

The logistic rule approved 34,023 validation applications. Of three candidate LightGBM cutoffs (9.50%, 9.60%, 10.00%), 9.60% came closest to that volume at 34,091 approvals. The model fingerprint and cutoff were frozen before test evaluation.

On the test set, the highest-risk decile contained 35.15% of all observed events. The largest calibration gap occurred in decile 3, where mean predicted PD was 9.91% and the observed rate was 10.95%.

## Power BI policy scenarios

![Validation dashboard showing cutoff sensitivity and expected loss at equal exposure](powerbi/dashboard_preview.png)

The overview uses logistic validation scores. At a 10% cutoff and 60% assumed loss given default (LGD), the policy retained 76.34% of exposure. Its expected loss rate was 2.62%, versus 4.54% across the full portfolio. At equal exposure, this corresponds to **42.22% lower modeled expected loss** than a random approval benchmark with the full portfolio's credit-weighted mean PD. Python and Power BI agreed within export rounding tolerances on 173 validation checks.

## Methodological boundaries

The holdout comparison measures portfolio composition under simulated rules applied to historical labels. Expected loss uses application credit amount as an exposure proxy and an assumed LGD. Changing a common LGD scales the expected loss amount and rate proportionally. It cancels from the relative reduction at equal exposure. The dataset supports an illustrative loss scenario. Estimating realized monetary savings would require observed exposure and recovery outcomes.

## Reproducing the frozen evaluation

The project uses DuckDB SQL, Python (pandas, scikit-learn and LightGBM) and Power BI. From the project root, with the processed feature table, fixed split IDs, trained model and frozen policy available locally, run:

```bash
python scripts/run_frozen_policy.py --split validation
python scripts/run_frozen_policy.py --split test
```

The runner verifies the model fingerprint, selects the fixed application IDs, scores each application and reports six policy metrics. The holdout notebook, `notebooks/11_holdout_evaluation.ipynb`, produces the model comparison, application-level decisions and decile summaries under `reports/day11/`.
