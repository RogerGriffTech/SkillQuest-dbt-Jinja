# 06 — Project variables and CLI overrides

**Project:** GamerData — Digital Gaming Marketplace  
**Scope:** Step 7 — Project variables and CLI overrides  
**Environment:** dbt Core 1.12.8, dbt-snowflake 1.12.6, Jinja 3.1.6, Python 3.13.14  
**Targets:** dev (GAMERDATA.DBT_DEV), prod (GAMERDATA.DBT_PROD)  
**Validation date:** December 30, 2026

## Objective

Build a purchase reporting model with a configurable reporting start date using `var('start_date', '2026-01-01')`. Demonstrate the fallback, project configuration, and command-line override, compare the generated SQL and resulting data, and restore the original reporting baseline.

## 7.1 — Approved model design

| Property | Design |
|---|---|
| Model | purchase_reporting |
| File | gamerdata/models/purchase_analysis/purchase_reporting.sql |
| Source | GAMERDATA.RAW.PURCHASES |
| Grain | One row per purchase |
| Materialization | Ordinary SQL view |
| Variable | start_date |
| Fallback | 2026-01-01 |
| Currency conversion | cents_to_dollars macro, default scale 2 |
| Reporting filter | purchase_date >= reporting_start_date (inclusive) |

The reporting cutoff is a business parameter, not a development-only data limit. Unlike the recent_purchases model, this model does not call limit_data_in_dev. It selects all purchases on or after the resolved reporting date.

## 7.2 — Jinja source and variable precedence

File: `gamerdata/models/purchase_analysis/purchase_reporting.sql`

The following source is a faithful functional reconstruction from the model design and the actual compiled SQL supplied during validation. The local source file was not directly accessible for a byte-for-byte comparison; comments and formatting may differ from the saved model.

```sql
{{ config(materialized='view') }}

{% set start_date = var('start_date', '2026-01-01') %}

SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    {{ cents_to_dollars('purchase_amount_cents') }}
        AS purchase_amount_dollars,

    CAST('{{ start_date }}' AS DATE)
        AS reporting_start_date

FROM {{ source('raw', 'purchases') }}

WHERE purchase_date >= CAST('{{ start_date }}' AS DATE)
```

The `var` function resolves a dbt variable at compilation. Assigning it to a Jinja variable with `set` lets the SELECT column and WHERE predicate reuse the same value. The quoted date literal is cast to Snowflake DATE. The currency conversion macro emits a SQL expression; it does not calculate individual purchase amounts in Jinja.

The effective precedence tested in this project, highest first, is:

1. CLI variable supplied with `--vars`.
2. Project variable in `dbt_project.yml`.
3. Model-level fallback in `var()` when the variable is absent.

![dbt variable precedence](images/variables_precedence.png)

## 7.3 — Model fallback

The start_date project variable was initially absent. The fallback resolved to January 1, 2026.

Reproduction commands (from the nested gamerdata dbt project directory):

```powershell
dbt compile --select purchase_reporting --target dev
dbt run --select purchase_reporting --target dev
```

### Actual compiled SQL

Artifact: `target/compiled/gamerdata/models/purchase_analysis/purchase_reporting.sql`. The SQL below is transcribed from the supplied compile output and inspected artifact; outer blank lines are omitted.

```sql
SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    ROUND((purchase_amount_cents) / 100.0, 2)
        AS purchase_amount_dollars,

    CAST('2026-01-01' AS DATE)
        AS reporting_start_date

FROM GAMERDATA.RAW.PURCHASES

WHERE purchase_date >= CAST('2026-01-01' AS DATE)
```

| Compilation validation | Actual |
|---|---|
| Fallback date occurrences | 2 |
| Reporting date resolved | True |
| Reporting filter resolved | True |
| Currency conversion present | True |
| Unresolved Jinja delimiters | 0 |
| Source reference resolved | True |

Model execution completed successfully (PASS=1, WARN=0, ERROR=0, total=1). The relation GAMERDATA.DBT_DEV.PURCHASE_REPORTING was confirmed to be a VIEW.

### Sample results

| Purchase ID | Player ID | Purchase date | Cents | Dollars | Reporting start date |
|---|---|---|---:|---:|---|
| PU00341 | PL0068 | 2026-01-01 | 1899 | 18.99 | 2026-01-01 |
| PU00805 | PL0664 | 2026-01-01 | 1999 | 19.99 | 2026-01-01 |
| PU01326 | PL0225 | 2026-01-01 | 7799 | 77.99 | 2026-01-01 |
| PU02044 | PL0149 | 2026-01-01 | 4999 | 49.99 | 2026-01-01 |
| PU02059 | PL0307 | 2026-01-01 | 1999 | 19.99 | 2026-01-01 |
| PU02436 | PL0920 | 2026-01-01 | 6699 | 66.99 | 2026-01-01 |
| PU03157 | PL0285 | 2026-01-01 | 6599 | 65.99 | 2026-01-01 |
| PU04001 | PL0957 | 2026-01-01 | 1999 | 19.99 | 2026-01-01 |
| PU02843 | PL0689 | 2026-01-02 | 999 | 9.99 | 2026-01-01 |
| PU03137 | PL0043 | 2026-01-02 | 3299 | 32.99 | 2026-01-01 |

The fallback returned 4,126 purchases, all unique, and $115,311.74 in revenue. It excluded 874 purchases (17.48% of the source), and both the filtered source count and monetary totals reconciled exactly.

## 7.4 — Project-level variable

The project was configured with the following top-level YAML mapping:

```yaml
vars:
  start_date: '2026-04-01'
```

The model source did not change. Parsing succeeded, and compilation and execution used the project value instead of the model fallback.

### Actual compiled SQL

```sql
SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    ROUND((purchase_amount_cents) / 100.0, 2)
        AS purchase_amount_dollars,

    CAST('2026-04-01' AS DATE)
        AS reporting_start_date

FROM GAMERDATA.RAW.PURCHASES

WHERE purchase_date >= CAST('2026-04-01' AS DATE)
```

| Compilation validation | Actual |
|---|---|
| Project date occurrences | 2 |
| Fallback date occurrences | 0 |
| Reporting date and filter resolved | True |
| Currency conversion present | True |
| Unresolved Jinja delimiters | 0 |
| Source reference resolved | True |

Execution completed successfully (PASS=1, WARN=0, ERROR=0, total=1).

### Sample results

| Purchase ID | Player ID | Purchase date | Cents | Dollars | Reporting start date |
|---|---|---|---:|---:|---|
| PU01729 | PL0621 | 2026-04-01 | 1099 | 10.99 | 2026-04-01 |
| PU02681 | PL0594 | 2026-04-01 | 1399 | 13.99 | 2026-04-01 |
| PU03708 | PL0826 | 2026-04-01 | 1199 | 11.99 | 2026-04-01 |
| PU04023 | PL0419 | 2026-04-01 | 999 | 9.99 | 2026-04-01 |
| PU04345 | PL0024 | 2026-04-01 | 99 | 0.99 | 2026-04-01 |
| PU04945 | PL0341 | 2026-04-01 | 7299 | 72.99 | 2026-04-01 |
| PU00327 | PL0556 | 2026-04-02 | 7899 | 78.99 | 2026-04-01 |
| PU01894 | PL0936 | 2026-04-02 | 7899 | 78.99 | 2026-04-01 |
| PU03170 | PL0826 | 2026-04-02 | 3299 | 32.99 | 2026-04-01 |
| PU03399 | PL0494 | 2026-04-02 | 1699 | 16.99 | 2026-04-01 |

The project configuration returned 3,601 purchases and $100,259.99 in revenue. Compared with the fallback this excluded an additional 525 purchases and $15,051.75 of revenue.

## 7.5 — CLI override

With the project value still set to April 1, a July 1 override was supplied to dbt compilation and execution. The following commands reproduce the scenario in PowerShell:

```powershell
dbt compile --select purchase_reporting --target dev --vars "start_date: '2026-07-01'"
dbt run --select purchase_reporting --target dev --vars "start_date: '2026-07-01'"
```

### Actual compiled SQL

```sql
SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    ROUND((purchase_amount_cents) / 100.0, 2)
        AS purchase_amount_dollars,

    CAST('2026-07-01' AS DATE)
        AS reporting_start_date

FROM GAMERDATA.RAW.PURCHASES

WHERE purchase_date >= CAST('2026-07-01' AS DATE)
```

| Compilation validation | Actual |
|---|---|
| CLI override date occurrences | 2 |
| Project date occurrences | 0 |
| Fallback date occurrences | 0 |
| Reporting date and filter resolved | True |
| Currency conversion present | True |
| Unresolved Jinja delimiters | 0 |

Execution completed successfully (PASS=1, WARN=0, ERROR=0, total=1).

![Compiled date substitution for all three scenarios](images/variables_compiled_dates.png)

### Sample results

| Purchase ID | Player ID | Purchase date | Cents | Dollars | Reporting start date |
|---|---|---|---:|---:|---|
| PU00356 | PL0725 | 2026-07-01 | 1999 | 19.99 | 2026-07-01 |
| PU00861 | PL0645 | 2026-07-01 | 3899 | 38.99 | 2026-07-01 |
| PU02394 | PL0625 | 2026-07-01 | 1599 | 15.99 | 2026-07-01 |
| PU03342 | PL0232 | 2026-07-01 | 1999 | 19.99 | 2026-07-01 |
| PU03349 | PL0924 | 2026-07-01 | 7499 | 74.99 | 2026-07-01 |
| PU03427 | PL0082 | 2026-07-01 | 1299 | 12.99 | 2026-07-01 |
| PU04110 | PL0561 | 2026-07-01 | 1099 | 10.99 | 2026-07-01 |
| PU04550 | PL0924 | 2026-07-01 | 5499 | 54.99 | 2026-07-01 |
| PU04833 | PL0379 | 2026-07-01 | 199 | 1.99 | 2026-07-01 |
| PU00267 | PL0743 | 2026-07-02 | 1699 | 16.99 | 2026-07-01 |

The CLI override returned 2,877 purchases and $79,537.23 in revenue. It overrode the project value without editing the model or YAML file.

### Consolidated date coverage and source reconciliation

| Validation | Model fallback | Project variable | CLI override |
|---|---:|---:|---:|
| Expected purchases | 4126 | 3601 | 2877 |
| Actual purchases | 4126 | 3601 | 2877 |
| Unique purchases | 4126 | 3601 | 2877 |
| Distinct reporting start dates | 1 | 1 | 1 |
| Reporting start date | 2026-01-01 | 2026-04-01 | 2026-07-01 |
| Earliest purchase date | 2026-01-01 | 2026-04-01 | 2026-07-01 |
| Latest purchase date | 2026-12-29 | 2026-12-29 | 2026-12-29 |
| Purchases before start date | 0 | 0 | 0 |
| Reporting date mismatches | 0 | 0 | 0 |
| Missing purchases | 0 | 0 | 0 |
| Unexpected purchases | 0 | 0 | 0 |
| Amount mismatches | 0 | 0 | 0 |
| Conversion mismatches | 0 | 0 | 0 |

### Complete reporting and financial comparison

| Scenario | Purchases | Excluded purchases | Total cents | Revenue | Dataset coverage | Revenue coverage |
|---|---:|---:|---:|---:|---:|---:|
| Full source | 5000 | 0 | 13853400 | $138,534.00 | 100.00% | 100.00% |
| Model fallback | 4126 | 874 | 11531174 | $115,311.74 | 82.52% | 83.24% |
| Project variable | 3601 | 1399 | 10025999 | $100,259.99 | 72.02% | 72.37% |
| CLI override | 2877 | 2123 | 7953723 | $79,537.23 | 57.54% | 57.41% |

![Purchase and revenue coverage](images/variables_reporting_coverage.png)

![Reporting financial reconciliation](images/variables_financial_reconciliation.png)

A later reporting start date narrows the data scope; these revenue differences are expected exclusions, not financial losses or reconciliation errors. Each model result reconciled exactly with the corresponding date-filtered source.

Compared with April 1, the July 1 override removed another 724 purchases and $20,722.76 from the report.

## 7.6 — Non-persistence and restoration

After the CLI run, compilation without --vars returned the April 1 literals exactly as in Section 7.4. A normal run replaced the view with the project-configured definition.

| Non-persistence validation | Actual |
|---|---|
| Execution | PASS=1, WARN=0, ERROR=0 |
| Purchases / unique purchases | 3601 / 3601 |
| Distinct reporting dates | 1 |
| Reporting start date | 2026-04-01 |
| Earliest / latest purchase date | 2026-04-01 / 2026-12-29 |
| Revenue | $100,259.99 |
| Reporting date mismatches | 0 |
| Purchases before start date | 0 |

The final project configuration was restored to:

```yaml
vars:
  start_date: '2026-01-01'
```

Compilation once again produced the January 1 SQL shown in Section 7.3, and execution succeeded. This final January date comes from the explicit project variable, not from fallback resolution; the fallback has the same value.

| Restored baseline validation | Actual |
|---|---|
| Execution | PASS=1, WARN=0, ERROR=0 |
| Expected / actual records | 4126 / 4126 |
| Unique purchases | 4126 |
| Distinct reporting dates | 1 |
| Reporting start date | 2026-01-01 |
| Earliest / latest purchase date | 2026-01-01 / 2026-12-29 |
| Revenue | $115,311.74 |
| Missing / unexpected purchases | 0 / 0 |
| Amount / conversion / reporting date mismatches | 0 / 0 / 0 |

![Temporary CLI override and restoration](images/variables_override_lifecycle.png)

The override is invocation-specific. It does not persist in dbt_project.yml, but the deployed SQL view retains the compiled predicate from its last successful run until replaced. Merely compiling a different variable value does not change the deployed view.

## 7.7 — Combined regression validation

Resource discovery returned 9 models, 16 source data tests, 3 sources, and 570 macros (including two GamerData macros).

Final production execution of recent_purchases succeeded (PASS=1). All nine development models compiled and ran successfully, with no warnings or errors in the reported final run. All 16 source data tests passed.

### Compiled SQL artifact inventory

| Compiled artifact | Length (bytes) |
|---|---:|
| jinja_conditionals.sql | 299 |
| jinja_expressions.sql | 197 |
| jinja_loops.sql | 374 |
| jinja_variables.sql | 662 |
| jinja_whitespace.sql | 320 |
| payment_method_pivot.sql | 1047 |
| purchase_currency_conversion.sql | 440 |
| purchase_reporting.sql | 376 |
| recent_purchases.sql (development) | 373 |

There were 9 model SQL artifacts and 16 source-test SQL artifacts, for a total of 25. The reported delimiter inspection found zero unresolved Jinja delimiters across all 25 artifacts.

**Artifact target correction:** the initial combined artifact check showed recent_purchases.sql at 270 bytes, reflecting the preceding production compilation. The final combined development compilation at 23:09 (reported local log time) succeeded and the subsequent artifact inspection confirmed the 373-byte development SQL below. This corrected the target-specific evidence without changing the model or rerunning unchanged tests.

```sql
SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    ROUND((purchase_amount_cents) / 100.0, 2)
        AS purchase_amount_dollars

FROM GAMERDATA.RAW.PURCHASES

WHERE 1 = 1

AND purchase_date BETWEEN
           DATEADD(day, -2, CURRENT_DATE())
           AND CURRENT_DATE()
```

The development artifact includes the inclusive three-calendar-day window. Production recent_purchases retains unrestricted history. Artifact paths can be overwritten by a later compile or run in a different target, so preserve the relevant SQL before changing targets.

### Final SQL view inventory and count reconciliation

All listed relations were confirmed as ordinary SQL views, not Snowflake materialized views.

| Environment | Model | Expected | Actual | Difference | Status |
|---|---|---:|---:|---:|---:|
| DEV | JINJA_CONDITIONALS | 5000 | 5000 | 0 | PASS |
| DEV | JINJA_EXPRESSIONS | 1000 | 1000 | 0 | PASS |
| DEV | JINJA_LOOPS | 4 | 4 | 0 | PASS |
| DEV | JINJA_VARIABLES | 5000 | 5000 | 0 | PASS |
| DEV | JINJA_WHITESPACE | 4 | 4 | 0 | PASS |
| DEV | PAYMENT_METHOD_PIVOT | 5000 | 5000 | 0 | PASS |
| DEV | PURCHASE_CURRENCY_CONVERSION | 5000 | 5000 | 0 | PASS |
| DEV | PURCHASE_REPORTING | 4126 | 4126 | 0 | PASS |
| DEV | RECENT_PURCHASES | 108 | 108 | 0 | PASS |
| PROD | RECENT_PURCHASES | 5000 | 5000 | 0 | PASS |

Development recent-purchases counts are a December 30, 2026 snapshot and can change as CURRENT_DATE advances.

### Final cross-model financial reconciliation

| Relation | Scope | Records | Dollars | Difference (cents) |
|---|---|---:|---:|---:|
| DEV.JINJA_CONDITIONALS | FULL | 5000 | 138534.00 | 0.00 |
| DEV.JINJA_VARIABLES | FULL | 5000 | 138534.00 | 0.00 |
| DEV.PAYMENT_METHOD_PIVOT | FULL | 5000 | 138534.00 | 0.00 |
| DEV.PURCHASE_CURRENCY_CONVERSION | FULL | 5000 | 138534.00 | 0.00 |
| DEV.PURCHASE_REPORTING | REPORTING | 4126 | 115311.74 | 0.00 |
| DEV.RECENT_PURCHASES | RECENT | 108 | 3133.92 | 0.00 |
| PROD.RECENT_PURCHASES | FULL | 5000 | 138534.00 | 0.00 |
| RAW_PAYMENTS | FULL | 6500 | 138534.00 | 0.00 |
| RAW_PURCHASES | FULL | 5000 | 138534.00 | 0.00 |

![Combined dbt regression results](images/variables_regression_summary.png)

## Conclusion

The model and its three variable precedence scenarios met the assignment requirement. The same Jinja template produced distinct and correct SQL date literals, the CLI override was successfully executed and shown not to persist in project configuration, and the original reporting baseline was restored. All source-to-model and cross-model reconciliations returned zero discrepancies.

The key learning is that dbt resolves var(), Jinja assignments, and macro calls while rendering SQL. Snowflake evaluates the generated date predicate and currency arithmetic when the view query executes. A compiled artifact is evidence of what dbt generated, while a database result is evidence of how the generated SQL behaves.

This completes Step 7 documentation. The next implementation topic is compile time versus SQL execution time, including the execute flag and run_query.
