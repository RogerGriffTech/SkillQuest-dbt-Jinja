# 04 — Dynamic payment method pivot

**Project:** GamerData — Digital Gaming Marketplace  
**Scope:** Step 5 — Dynamic payment method pivot  
**Environment:** dbt Core 1.12.8, dbt-snowflake 1.12.6, Jinja 3.1.6, Python 3.13.14  
**Target:** dev — GAMERDATA.DBT_DEV  
**Validation date:** December 30, 2026

## Objective

Use a Jinja list and a `for` loop to generate reusable SQL columns for each supported payment method. Prevent a trailing comma using `loop.last`, inspect the compiled SQL before execution, and validate purchase-level structural and financial integrity.

GamerData's finance team needs a purchase-level view of payment amounts, including purchases paid using more than one payment method. The raw payments table has 6,500 records across 5,000 purchases: 3,500 single-payment purchases and 1,500 split-payment purchases. Each split payment uses two distinct methods under the source-data generation rules.

## 5.0 — Environment readiness

After resuming the project, the Python executable resolved to the project's virtual environment, the Snowflake password environment variable was present (value not disclosed), and dbt Core 1.12.8 and adapter 1.12.6 matched the prior configuration. Both dev and prod connectivity checks passed. Project parsing was successful with no warnings reported; discovery returned five existing models, 16 data tests, three sources and 568 macros. All 16 source tests passed. The five existing views retained their expected record counts. These checks are separate from the 24 validation activities reported below.

## 5.1 — Approved model design

| Property | Configuration |
|---|---|
| Model | payment_method_pivot |
| Source | GAMERDATA.RAW.PAYMENTS |
| Relation | GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT |
| Materialization | Ordinary SQL view |
| Source grain | One record per payment |
| Output grain | One record per purchase |
| Source row count | 6,500 |
| Output row count | 5,000 |
| Aggregation | Conditional SUM grouped by purchase_id |
| Currency representation | Integer cents |

The model retains three static columns (purchase_id, payment_count, total_amount_cents) and generates five payment method amount columns. The payment method list is explicitly configured, not discovered from warehouse data at runtime.

![Actual split-payment transformation for purchase PU00005](images/pivot_purchase_transformation.png)

## 5.2 — Jinja source

Source: `gamerdata/models/payment_analysis/payment_method_pivot.sql`. The following is the model provided and saved for this exercise.

```sql
{# Generate purchase-level payment method columns dynamically #}

{{ config(materialized='view') }}

{% set payment_methods = [
    'paypal',
    'credit_card',
    'debit_card',
    'gift_card',
    'digital_wallet'
] %}

SELECT
    purchase_id,
    COUNT(*) AS payment_count,
    SUM(amount_cents) AS total_amount_cents,

    {% for method in payment_methods -%}
    SUM(
        CASE
            WHEN payment_method = '{{ method }}'
                THEN amount_cents
            ELSE 0
        END
    ) AS {{ method }}_amount_cents{% if not loop.last %},{% endif %}
    {% endfor -%}

FROM {{ source('raw', 'payments') }}

GROUP BY purchase_id
```

The first Jinja expression includes a dbt configuration directive, while the set statement defines the list. Each iteration emits a conditional aggregate with an SQL string literal and a generated alias. The static fields precede the loop; the loop emits a comma only if the current iteration is not the last one.

![Generated SQL columns and conditional comma placement](images/pivot_jinja_loop.png)

The loop runs five times at compile time, regardless of the number of payment records. Snowflake later evaluates the conditional aggregations against the actual data. The materialization is an ordinary view, so its SELECT is evaluated when queried.

## 5.3 — Compilation and compiled SQL inspection

Commands, from the nested dbt project:

```powershell
dbt compile --select payment_method_pivot --target dev
Get-Content .\target\compiled\gamerdata\models\payment_analysis\payment_method_pivot.sql
```

Actual compiled SQL, transcribed from the supplied compile output and matching file inspection. Outer blank lines and final newline are omitted; the indentation before FROM is retained from the transcript.

```sql
SELECT
    purchase_id,
    COUNT(*) AS payment_count,
    SUM(amount_cents) AS total_amount_cents,

    SUM(
        CASE
            WHEN payment_method = 'paypal'
                THEN amount_cents
            ELSE 0
        END
    ) AS paypal_amount_cents,
    SUM(
        CASE
            WHEN payment_method = 'credit_card'
                THEN amount_cents
            ELSE 0
        END
    ) AS credit_card_amount_cents,
    SUM(
        CASE
            WHEN payment_method = 'debit_card'
                THEN amount_cents
            ELSE 0
        END
    ) AS debit_card_amount_cents,
    SUM(
        CASE
            WHEN payment_method = 'gift_card'
                THEN amount_cents
            ELSE 0
        END
    ) AS gift_card_amount_cents,
    SUM(
        CASE
            WHEN payment_method = 'digital_wallet'
                THEN amount_cents
            ELSE 0
        END
    ) AS digital_wallet_amount_cents
    FROM GAMERDATA.RAW.PAYMENTS

GROUP BY purchase_id
```

| Validation metric | Expected | Actual |
|---|---:|---:|
| Expected payment columns | 5 | 5 |
| Generated payment columns | 5 | 5 |
| Unique payment columns | 5 | 5 |
| Missing payment columns | 0 | 0 |
| Unexpected payment columns | 0 | 0 |
| Trailing comma detected | False | False |
| Unresolved Jinja delimiters | 0 | 0 |
| Source reference resolved | True | True |

Compilation, artifact inspection and programmatic syntax checks all passed. The final compiled model artifact measured 1,047 bytes during combined compilation. The indented FROM is cosmetic; no trailing comma appears before it. The source is resolved to GAMERDATA.RAW.PAYMENTS.

## 5.4 — Model execution

```powershell
dbt run --select payment_method_pivot --target dev
```

Execution reported PASS=1, WARN=0, ERROR=0, SKIP=0, NO-OP=0, REUSED=0, TOTAL=1. View creation took 0.88 seconds; total dbt run time was 3.49 seconds with four threads. These are deployment timings, not measured SELECT query performance.

Snowflake confirmed GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT exists with relation type VIEW.

### Single-payment examples

All amounts in the following two tables are in cents.

| Purchase ID | Payment count | Total | PayPal | Credit card | Debit card | Gift card | Digital wallet |
|---|---:|---:|---:|---:|---:|---:|---:|
| PU00001 | 1 | 1599 | 1599 | 0 | 0 | 0 | 0 |
| PU00002 | 1 | 2999 | 0 | 2999 | 0 | 0 | 0 |
| PU00003 | 1 | 6699 | 0 | 0 | 6699 | 0 | 0 |
| PU00004 | 1 | 3599 | 3599 | 0 | 0 | 0 | 0 |
| PU00007 | 1 | 2599 | 0 | 0 | 2599 | 0 | 0 |
| PU00010 | 1 | 99 | 99 | 0 | 0 | 0 | 0 |
| PU00011 | 1 | 1799 | 0 | 1799 | 0 | 0 | 0 |
| PU00012 | 1 | 599 | 0 | 599 | 0 | 0 | 0 |
| PU00013 | 1 | 1399 | 1399 | 0 | 0 | 0 | 0 |
| PU00014 | 1 | 1199 | 0 | 0 | 0 | 1199 | 0 |

### Split-payment examples

| Purchase ID | Payment count | Total | PayPal | Credit card | Debit card | Gift card | Digital wallet |
|---|---:|---:|---:|---:|---:|---:|---:|
| PU00005 | 2 | 6199 | 5809 | 0 | 390 | 0 | 0 |
| PU00006 | 2 | 2399 | 1556 | 0 | 843 | 0 | 0 |
| PU00008 | 2 | 1099 | 386 | 713 | 0 | 0 | 0 |
| PU00009 | 2 | 3299 | 2913 | 0 | 0 | 386 | 0 |
| PU00019 | 2 | 1699 | 1056 | 0 | 0 | 643 | 0 |
| PU00020 | 2 | 499 | 193 | 306 | 0 | 0 | 0 |
| PU00022 | 2 | 1999 | 6 | 1993 | 0 | 0 | 0 |
| PU00025 | 2 | 699 | 457 | 242 | 0 | 0 | 0 |
| PU00030 | 2 | 399 | 0 | 200 | 199 | 0 | 0 |
| PU00031 | 2 | 3499 | 889 | 0 | 2610 | 0 | 0 |

All 20 sampled records behaved as expected. In PU00005, 5,809 cents through PayPal and 390 cents through debit card reconcile to 6,199 cents, with no amount allocated to the other methods.

## 5.5 — Structural and financial integrity

Snowflake validation queries are retained in `validations/validate_payment_method_pivot.sql` in the repository. Each saved block has a descriptive comment directly preceding its SQL. The validation labels in this write-up identify the returned results.

### Purchase grain and primary key uniqueness

| Total records | Unique purchases | Duplicate purchase IDs | Null purchase IDs |
|---:|---:|---:|---:|
| 5000 | 5000 | 0 | 0 |

### Generated column definitions

| Position | Column | Data type | Numeric precision | Numeric scale |
|---:|---|---|---:|---:|
| 1 | PURCHASE_ID | TEXT | — | — |
| 2 | PAYMENT_COUNT | NUMBER | 18 | 0 |
| 3 | TOTAL_AMOUNT_CENTS | NUMBER | 24 | 0 |
| 4 | PAYPAL_AMOUNT_CENTS | NUMBER | 24 | 0 |
| 5 | CREDIT_CARD_AMOUNT_CENTS | NUMBER | 24 | 0 |
| 6 | DEBIT_CARD_AMOUNT_CENTS | NUMBER | 24 | 0 |
| 7 | GIFT_CARD_AMOUNT_CENTS | NUMBER | 24 | 0 |
| 8 | DIGITAL_WALLET_AMOUNT_CENTS | NUMBER | 24 | 0 |

### Payment count distribution

| Payment count | Purchases | Share |
|---:|---:|---:|
| 1 | 3,500 | 70.00% |
| 2 | 1,500 | 30.00% |

The model has 5,000 rows, a reduction of 1,500 rows (23.08%) from the 6,500 input payment rows due to aggregation, with no loss of purchase coverage. The 3,500 + 2 × 1,500 payment records reconcile to 6,500.

![Source to purchase-grain aggregation and payment structure](images/pivot_purchase_grain.png)

### Payment method coverage and completeness

| Purchases | Method-count mismatches | Invalid payment counts | Rows with null values | Rows with invalid amounts |
|---:|---:|---:|---:|---:|
| 5000 | 0 | 0 | 0 | 0 |

### Purchase-level payment amount reconciliation

| Purchases | Mismatched purchases | Total payment cents | Total pivoted cents | Absolute difference (cents) |
|---:|---:|---:|---:|---:|
| 5000 | 0 | 13853400 | 13853400 | 0 |

### Source-to-pivot purchase reconciliation

| Source purchases | Pivot purchases | Missing | Unexpected | Count mismatches | Amount mismatches |
|---:|---:|---:|---:|---:|---:|
| 5000 | 5000 | 0 | 0 | 0 | 0 |

### Purchase-level payment method reconciliation

Snowflake UNPIVOT reverses the five payment columns into purchase-method pairs. Full outer reconciliation against grouped raw payments checks all purchase-method combinations, including zero allocations. This validates the assignment of amounts to individual methods rather than just aggregate totals.

| Evaluated combinations | Mismatched combinations | Absolute difference (cents) |
|---:|---:|---:|
| 25000 | 0 | 0 |

![Purchase and method reconciliation at individual record grain](images/pivot_integrity_checks.png)

### Payment method financial distribution

| Payment method | Source payment records | Record share | Source amount (cents) | Pivot amount (cents) | Difference (cents) | Amount (USD) | Revenue share |
|---|---:|---:|---:|---:|---:|---:|---:|
| paypal | 2,129 | 32.75% | 4,621,314 | 4,621,314 | 0 | 46,213.14 | 33.36% |
| credit_card | 1,689 | 25.98% | 3,601,391 | 3,601,391 | 0 | 36,013.91 | 26.00% |
| debit_card | 1,365 | 21.00% | 2,891,973 | 2,891,973 | 0 | 28,919.73 | 20.88% |
| gift_card | 798 | 12.28% | 1,632,809 | 1,632,809 | 0 | 16,328.09 | 11.79% |
| digital_wallet | 519 | 7.98% | 1,105,913 | 1,105,913 | 0 | 11,059.13 | 7.98% |
| **Total** | **6,500** | **100.00%** | **13,853,400** | **13,853,400** | **0** | **138,534.00** | **100.00%** |

Record share is calculated from payment record counts; revenue share is calculated from payment amounts. Rounded individual percentages may sum to 99.99% or 100.01%.

![Relative shares of payment frequency and revenue](images/pivot_payment_distribution.png)

![Actual revenue by payment method](images/pivot_revenue_by_method.png)

![Source versus pivot financial reconciliation by method](images/pivot_method_reconciliation.png)

PayPal is the leading method by both count and revenue. Its transaction-frequency share is 32.75%, while its revenue share is 33.36%. All five payment method allocations exactly reconcile.

## 5.6 — Combined regression validation

```powershell
dbt ls --resource-type model
dbt compile --target dev
dbt run --target dev
dbt test --select source:raw --target dev
```

Discovery returned six models, 16 data tests, three sources and 568 macros. Compilation completed against dev with four threads. The recursive artifact scan found 22 SQL files, not merely the six model files, because compiled source tests are also stored under the models directory.

| Compiled artifact type | Count |
|---|---:|
| Model SQL | 6 |
| Accepted-values test SQL | 4 |
| Not-null test SQL | 7 |
| Relationship test SQL | 2 |
| Unique test SQL | 3 |
| **Total** | **22** |

All 22 compiled SQL files passed the unresolved Jinja delimiter scan with zero occurrences. Actual model artifact lengths:

| Compiled model SQL | Size (bytes) |
|---|---:|
| jinja_conditionals.sql | 299 |
| jinja_expressions.sql | 197 |
| jinja_loops.sql | 374 |
| jinja_variables.sql | 662 |
| jinja_whitespace.sql | 320 |
| payment_method_pivot.sql | 1047 |

Combined execution: PASS=6, WARN=0, ERROR=0, SKIP=0, NO-OP=0, REUSED=0, TOTAL=6. Source regression: PASS=16, WARN=0, ERROR=0, SKIP=0, NO-OP=0, REUSED=0, TOTAL=16.

### Final development view inventory and record count reconciliation

All six relations are ordinary Snowflake SQL views (VIEW), not materialized views.

| Model | Relation type | Expected rows | Actual rows | Difference | Status |
|---|---|---:|---:|---:|---|
| JINJA_CONDITIONALS | VIEW | 5,000 | 5,000 | 0 | PASS |
| JINJA_EXPRESSIONS | VIEW | 1,000 | 1,000 | 0 | PASS |
| JINJA_LOOPS | VIEW | 4 | 4 | 0 | PASS |
| JINJA_VARIABLES | VIEW | 5,000 | 5,000 | 0 | PASS |
| JINJA_WHITESPACE | VIEW | 4 | 4 | 0 | PASS |
| PAYMENT_METHOD_PIVOT | VIEW | 5,000 | 5,000 | 0 | PASS |

### Final cross-model financial reconciliation

| Relation | Record count | Total amount (cents) | Amount (USD) | Difference from raw purchases (cents) |
|---|---:|---:|---:|---:|
| JINJA_CONDITIONALS | 5000 | 13853400 | 138534.00 | 0 |
| JINJA_VARIABLES | 5000 | 13853400 | 138534.00 | 0 |
| PAYMENT_METHOD_PIVOT | 5000 | 13853400 | 138534.00 | 0 |
| RAW_PAYMENTS | 6500 | 13853400 | 138534.00 | 0 |
| RAW_PURCHASES | 5000 | 13853400 | 138534.00 | 0 |

![Combined dbt regression results](images/pivot_regression_summary.png)

### Validation activity summary

| Stage | Validation activities | Passed |
|---|---:|---:|
| 5.3 — Compilation | 3 | 3 |
| 5.4 — Execution | 4 | 4 |
| 5.5 — Structural and financial integrity | 8 | 8 |
| 5.6 — Combined regression | 9 | 9 |
| **Total** | **24** | **24** |

These are reported validation blocks, not 24 dbt data tests; the 16-test regression suite is one activity. Separate environment readiness checks are excluded. Results are transcribed from the submitted dbt, PowerShell and Snowflake output, not independent executions from this document-generation environment.

## Findings and lessons learned

- A Jinja for loop eliminates repeated conditional aggregation code while preserving predictable column order.
- Using `loop.last` prevents a trailing comma in a dynamically generated SELECT list.
- Jinja runs during dbt compilation; warehouse-side aggregation operates on payment records when the generated SQL is queried.
- The approved list is explicit: adding a new payment method requires updating the list and validating source coverage. The list does not detect new warehouse values automatically. An empty list would leave a trailing comma after the static columns; the five-method list in this project is nonempty.
- A purchase can use several payment methods; aggregate at purchase grain to avoid duplicating purchase revenue in downstream joins.
- Aggregate revenue reconciliation alone is insufficient to establish correct attribution. The 25,000 purchase-method checks provide stronger evidence.
- Retaining amounts in integer cents avoids premature currency rounding.
- All six models and 16 source data tests passed regression; no revenue was lost.
- The working loop without a trailing comma directly addresses the assignment's 5 XP criterion. Reusable macro development and project variable overrides follow in subsequent steps.
