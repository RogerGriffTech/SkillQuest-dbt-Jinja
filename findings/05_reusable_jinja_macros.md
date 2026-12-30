# 05 — Reusable Jinja macros

**Project:** GamerData — Digital Gaming Marketplace  
**Scope:** Step 6 — Reusable Jinja macros  
**Environment:** dbt Core 1.12.8, dbt-snowflake 1.12.6, Jinja 3.1.6, Python 3.13.14  
**Targets:** dev (GAMERDATA.DBT_DEV) and prod (GAMERDATA.DBT_PROD)  
**Validation date:** December 30, 2026

## Objective

Create two parameterized Jinja macros with defaults, use them in dbt models, verify the generated SQL, and validate results across data and environments. The currency conversion macro centralizes cents-to-dollars logic; the date filter macro limits output in development while preserving full history in production.

## 6.1 — Approved design

| Macro | Required argument | Optional argument | Behavior |
|---|---|---|---|
| cents_to_dollars | column | scale=2 | Convert cents to dollars and round to requested scale |
| limit_data_in_dev | column | days=3 | Generate an inclusive calendar-day date filter only for target.name == 'dev' |

| Model | Macro usage | Materialization |
|---|---|---|
| purchase_currency_conversion | cents_to_dollars with default, 0, 3 scales | Ordinary SQL view |
| recent_purchases | cents_to_dollars and limit_data_in_dev | Ordinary SQL view |

Both models use GAMERDATA.RAW.PURCHASES at purchase grain; the development recent-purchases view applies a subset filter. Production is intentionally unrestricted.

## 6.2 — Currency conversion macro

File: `gamerdata/macros/cents_to_dollars.sql`

```sql
{# Convert integer cents to dollars using configurable rounding precision #}

{% macro cents_to_dollars(column, scale=2) -%}
    ROUND(({{ column }}) / 100.0, {{ scale }})
{%- endmacro %}
```

The required column argument is a SQL identifier or expression passed as Jinja text. Parentheses preserve expression grouping, for example when the argument contains addition. The decimal divisor and scale govern Snowflake rounding. The default scale is two; callers can explicitly override it.

Macro parsing completed without warnings. Manifest registration returned name cents_to_dollars, package gamerdata, resource type macro and original file path macros\cents_to_dollars.sql.

## 6.3 — Currency conversion model

File: `gamerdata/models/purchase_analysis/purchase_currency_conversion.sql`

```sql
{# Demonstrate currency conversion using default and overridden macro arguments #}

{{ config(materialized='view') }}

SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    {{ cents_to_dollars('purchase_amount_cents') }}
        AS purchase_amount_dollars,

    {{ cents_to_dollars('purchase_amount_cents', scale=0) }}
        AS purchase_amount_dollars_rounded,

    {{ cents_to_dollars('purchase_amount_cents', scale=3) }}
        AS purchase_amount_dollars_extended

FROM {{ source('raw', 'purchases') }}
```

### Actual compiled SQL

File: `target/compiled/gamerdata/models/purchase_analysis/purchase_currency_conversion.sql`. The SQL is transcribed from the user's compile output and matching artifact inspection; outer blank lines are omitted.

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

    ROUND((purchase_amount_cents) / 100.0, 0)
        AS purchase_amount_dollars_rounded,

    ROUND((purchase_amount_cents) / 100.0, 3)
        AS purchase_amount_dollars_extended

FROM GAMERDATA.RAW.PURCHASES
```

![Reusable currency conversion macro and default or overridden scale](images/macros_currency_arguments.png)

| Compilation validation | Actual |
|---|---|
| GeneratedRoundExpressions | 3 |
| DefaultScaleResolved | True |
| ScaleZeroResolved | True |
| ScaleThreeResolved | True |
| UnresolvedJinjaDelimiters | 0 |
| SourceReferenceResolved | True |

The model compiled successfully and dbt execution reported PASS=1, WARN=0, ERROR=0, SKIP=0, NO-OP=0, REUSED=0, TOTAL=1. Snowflake confirmed GAMERDATA.DBT_DEV.PURCHASE_CURRENCY_CONVERSION is an ordinary VIEW.

### Sample records

| Purchase ID | Amount (cents) | Default scale 2 | Scale 0 | Scale 3 |
|---|---:|---:|---:|---:|
| PU00001 | 1599 | 15.99 | 16 | 15.990 |
| PU00002 | 2999 | 29.99 | 30 | 29.990 |
| PU00003 | 6699 | 66.99 | 67 | 66.990 |
| PU00004 | 3599 | 35.99 | 36 | 35.990 |
| PU00005 | 6199 | 61.99 | 62 | 61.990 |
| PU00006 | 2399 | 23.99 | 24 | 23.990 |
| PU00007 | 2599 | 25.99 | 26 | 25.990 |
| PU00008 | 1099 | 10.99 | 11 | 10.990 |
| PU00009 | 3299 | 32.99 | 33 | 32.990 |
| PU00010 | 99 | 0.99 | 1 | 0.990 |

### Column definitions

| Position | Column | Data type | Numeric precision | Numeric scale |
|---:|---|---|---:|---:|
| 1 | PURCHASE_ID | TEXT | — | — |
| 2 | PLAYER_ID | TEXT | — | — |
| 3 | PRODUCT_NAME | TEXT | — | — |
| 4 | PRODUCT_TYPE | TEXT | — | — |
| 5 | PURCHASE_DATE | DATE | — | — |
| 6 | PURCHASE_AMOUNT_CENTS | NUMBER | 12 | 0 |
| 7 | PURCHASE_AMOUNT_DOLLARS | NUMBER | 19 | 2 |
| 8 | PURCHASE_AMOUNT_DOLLARS_ROUNDED | NUMBER | 19 | 0 |
| 9 | PURCHASE_AMOUNT_DOLLARS_EXTENDED | NUMBER | 19 | 3 |

### Structural and calculation accuracy

| Metric | Actual |
|---|---:|
| Source records | 5000 |
| Model records | 5000 |
| Record-count difference | 0 |
| Unique purchases | 5000 |
| Duplicate purchase IDs | 0 |
| Null purchase IDs | 0 |
| Purchases assessed for calculation accuracy | 5000 |
| Default scale conversion mismatches | 0 |
| Scale-zero mismatches | 0 |
| Scale-three mismatches | 0 |
| Rows with null converted values | 0 |
| Missing source purchases | 0 |
| Unexpected model purchases | 0 |
| Source amount mismatches | 0 |
| Converted amount mismatches | 0 |

Independent calculation checks used reverse conversion to cents for scales two and three and FLOOR((purchase_amount_cents + 50) / 100.0) for positive whole-dollar rounding. Source-to-model reconciliation used purchase ID and amount comparisons.

### Aggregate precision comparison

| Metric | Actual |
|---|---:|
| Purchase count | 5000 |
| Total amount (cents) | 13853400 |
| Total default scale (USD) | 138534.00 |
| Total scale zero (USD) | 138584 |
| Total scale three (USD) | 138534.000 |
| Whole-dollar rounding difference (USD) | 50.00 |
| Extended precision difference (USD) | 0.000 |

![Currency precision and cumulative rounding impact](images/macros_currency_precision.png)

The approved generated purchase prices end in .99; whole-dollar rounding of each positive purchase adds one cent per row, giving 5,000 cents ($50.00) across 5,000 rows. The observed difference is expected rounding behavior, not a reconciliation failure. Three decimal places add display precision but not economic value because the original prices are integer cents. Two decimal places preserve the full source amount for standard financial reporting.

## 6.4 — Development date-filter macro

File: `gamerdata/macros/limit_data_in_dev.sql`

```sql
{# Restrict development data to a configurable recent date window #}

{% macro limit_data_in_dev(column, days=3) -%}

    {% if target.name == 'dev' -%}
        AND {{ column }} BETWEEN
            DATEADD(day, {{ 1 - days }}, CURRENT_DATE())
            AND CURRENT_DATE()
    {%- endif %}

{%- endmacro %}
```

The intended days argument is a positive integer. Because BETWEEN includes both boundaries, the offset is 1 - days. The three-day default therefore includes today and the two preceding calendar days; the seven-day override includes today and six preceding dates. The date column in this exercise has SQL DATE type. For timestamp columns, boundary handling would need separate consideration. The macro emits an AND predicate and expects an existing WHERE clause.

Parsing succeeded. Manifest registration returned name limit_data_in_dev, package gamerdata, resource type macro and original file path macros\limit_data_in_dev.sql. No warnings or errors were reported.

## 6.5 — Environment-specific model

File: `gamerdata/models/purchase_analysis/recent_purchases.sql`

```sql
{# Demonstrate reusable currency conversion and environment-specific filtering #}

{{ config(materialized='view') }}

SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    {{ cents_to_dollars('purchase_amount_cents') }}
        AS purchase_amount_dollars

FROM {{ source('raw', 'purchases') }}

WHERE 1 = 1

{{ limit_data_in_dev('purchase_date') }}
```

The same source generates different SQL when the active target changes. WHERE 1 = 1 is a valid predicate even when the macro emits no date filter. Compile and inspect the target artifact after each target selection.

### Actual compiled SQL — development, default 3 days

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

### Actual compiled SQL — production, default 3 days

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
```

![Conditional SQL generation based on active target](images/macros_target_compilation.png)

| Compilation check | Development | Production |
|---|---|---|
| CurrencyConversionPresent | True | True |
| DevelopmentDateFilterPresent | True | False |
| DATEADD present | Yes, offset -2 | False |
| CURRENT_DATE present | Yes, upper boundary present | False |
| UnresolvedJinjaDelimiters | 0 | 0 |

Both compilation and file inspection matched the expected control flow. Indentation in the actual development output is preserved above; it does not change the SQL behavior.

### Execution and view existence

Both `dbt run --select recent_purchases --target dev` and `dbt run --select recent_purchases --target prod` completed with PASS=1, WARN=0, ERROR=0, SKIP=0, NO-OP=0, REUSED=0, TOTAL=1.

| Database | Schema | Relation | Type |
|---|---|---|---|
| GAMERDATA | DBT_DEV | RECENT_PURCHASES | VIEW |
| GAMERDATA | DBT_PROD | RECENT_PURCHASES | VIEW |

### Current development date window

| Current session date | Expected start | Expected end | Included calendar days |
|---|---|---|---:|
| 2026-12-30 | 2026-12-28 | 2026-12-30 | 3 |

![Actual three-day development window and populated dates](images/macros_default_date_window.png)

### Development samples

| Purchase ID | Player ID | Purchase date | Amount (cents) | Amount (USD) |
|---|---|---|---:|---:|
| PU00005 | PL0764 | 2026-12-29 | 6199 | 61.99 |
| PU00006 | PL0037 | 2026-12-29 | 2399 | 23.99 |
| PU00007 | PL0912 | 2026-12-29 | 2599 | 25.99 |
| PU00009 | PL0574 | 2026-12-29 | 3299 | 32.99 |
| PU00017 | PL0469 | 2026-12-29 | 1299 | 12.99 |
| PU00027 | PL0944 | 2026-12-29 | 7399 | 73.99 |
| PU00028 | PL0556 | 2026-12-29 | 2699 | 26.99 |
| PU00034 | PL0772 | 2026-12-29 | 2299 | 22.99 |
| PU00035 | PL0631 | 2026-12-29 | 1799 | 17.99 |
| PU00040 | PL0774 | 2026-12-29 | 1699 | 16.99 |

### Environment record counts and date coverage

| Environment | Purchases | Unique purchases | Distinct purchase dates | Earliest date | Latest date |
|---|---:|---:|---:|---|---|
| RAW | 5000 | 5000 | 633 | 2025-01-09 | 2026-12-29 |
| DEV | 108 | 108 | 2 | 2026-12-28 | 2026-12-29 |
| PROD | 5000 | 5000 | 633 | 2025-01-09 | 2026-12-29 |

The December 30 boundary is included but has no source purchases because the last generated purchase date was December 29. A three-calendar-day window does not require three populated dates.

### Filter accuracy and source-to-model reconciliation

The 108 development rows had zero purchases before the window, after the window, with null dates or with currency conversion mismatches.

| Environment | Expected rows | Actual rows | Missing | Unexpected | Amount mismatches | Conversion mismatches |
|---|---:|---:|---:|---:|---:|---:|
| DEV | 108 | 108 | 0 | 0 | 0 | 0 |
| PROD | 5000 | 5000 | 0 | 0 | 0 | 0 |

### Financial comparison and data reduction

| Environment | Purchases | Total cents | Total USD | Full dataset coverage | Output row reduction |
|---|---:|---:|---:|---:|---:|
| DEV | 108 | 313392 | 3133.92 | 2.16% | 97.84% |
| PROD | 5000 | 13853400 | 138534.00 | 100.00% | 0.00% |

![Default development versus production output coverage](images/macros_environment_coverage.png)

The filter excludes 4,892 output rows in development. This is measured output-row reduction, not a measured reduction in scanned bytes, compute costs, or execution time.

## 6.6 — Overridden macro argument

Temporarily replace the last line of recent_purchases.sql with:

```jinja
{{ limit_data_in_dev('purchase_date', days=7) }}
```

The macro definition was not changed. The rest of the model remained identical.

### Actual compiled SQL — development, 7 days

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
            DATEADD(day, -6, CURRENT_DATE())
            AND CURRENT_DATE()
```

| Compilation check | Actual |
|---|---|
| OverriddenDateOffsetResolved | True |
| DefaultDateOffsetPresent | False |
| DevelopmentDateFilterPresent | True |
| CurrencyConversionPresent | True |
| UnresolvedJinjaDelimiters | 0 |

### Actual compiled SQL — production, 7 days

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
```

Production compilation remained unrestricted even with an explicit days argument. The existing production view already had equivalent SQL, so this temporary override did not require replacing it. Final production execution was subsequently repeated during regression.

### Seven-day execution and coverage

Development execution of the overridden model reported PASS=1, WARN=0, ERROR=0, SKIP=0, NO-OP=0, REUSED=0, TOTAL=1.

| Session date | Expected start | Expected end | Purchases | Unique purchases | Populated dates | Earliest | Latest |
|---|---|---|---:|---:|---:|---|---|
| 2026-12-30 | 2026-12-24 | 2026-12-30 | 230 | 230 | 6 | 2026-12-24 | 2026-12-29 |

![Seven-day override and additional calendar dates](images/macros_override_date_window.png)

All 230 rows passed date and currency checks: zero purchases before or after the window, zero null dates and zero currency conversion mismatches.

| Expected rows | Actual rows | Missing | Unexpected | Amount mismatches | Conversion mismatches |
|---:|---:|---:|---:|---:|---:|
| 230 | 230 | 0 | 0 | 0 | 0 |

### Default, override and production comparison

| Scenario | Purchases | Amount (cents) | Amount (USD) | Dataset coverage | Output row reduction |
|---|---:|---:|---:|---:|---:|
| DEFAULT_3_DAYS | 108 | 313392 | 3133.92 | 2.16% | 97.84% |
| OVERRIDE_7_DAYS | 230 | 650070 | 6500.70 | 4.60% | 95.40% |
| PRODUCTION_UNRESTRICTED | 5000 | 13853400 | 138534.00 | 100.00% | 0.00% |

The seven-day override included 122 additional purchases (+112.96% compared with the default 108) and $3,366.78 in additional revenue coverage. Each environment was reconciled against its proper source scope.

### Restore the approved default

The last model line was restored to:

```jinja
{{ limit_data_in_dev('purchase_date') }}
```

Actual restored compilation matched the earlier development SQL, including DATEADD(day, -2, CURRENT_DATE()) and the upper boundary AND CURRENT_DATE(). The restored model executed successfully (PASS=1, zero warnings/errors).

| Expected records | Actual records | Unique purchases | Earliest | Latest | Total USD | Missing | Unexpected | Amount mismatches | Conversion mismatches |
|---:|---:|---:|---|---|---:|---:|---:|---:|---:|
| 108 | 108 | 108 | 2026-12-28 | 2026-12-29 | 3133.92 | 0 | 0 | 0 | 0 |

![Scenario comparison and restored default baseline](images/macros_scenario_comparison.png)

## 6.7 — Combined regression validation

Discovery returned eight models, 16 data tests, three sources and 570 macros (including dbt and adapter macros). After final production execution, dbt reported that partial parsing could not be reused following config/profile/target changes; it performed a full parse and successfully compiled the development project using four threads.

| Validation | Actual result |
|---|---|
| Final production model execution | PASS=1, WARN=0, ERROR=0 |
| Combined development compilation | Successful; 8 models, 16 tests, 3 sources, 570 macros |
| Compiled model SQL files | 8 |
| Compiled source-test SQL files | 16 |
| Total compiled SQL artifacts | 24 |
| Delimiter inspection | 24 PASS; 0 unresolved Jinja delimiters in each |
| Combined development model execution | PASS=8, WARN=0, ERROR=0, SKIP=0, NO-OP=0, REUSED=0, TOTAL=8 |
| Source data quality regression | PASS=16, WARN=0, ERROR=0, SKIP=0, NO-OP=0, REUSED=0, TOTAL=16 |

### Actual compiled model file sizes

| Model | Bytes |
|---|---:|
| jinja_conditionals.sql | 299 |
| jinja_expressions.sql | 197 |
| jinja_loops.sql | 374 |
| jinja_variables.sql | 662 |
| jinja_whitespace.sql | 320 |
| payment_method_pivot.sql | 1047 |
| purchase_currency_conversion.sql | 440 |
| recent_purchases.sql | 373 |

The 16 additional source-test artifacts cover four accepted-values, seven not-null, two relationship, and three uniqueness tests. All passed.

### Final view inventory and count reconciliation

| Environment | Model | Relation type | Expected rows | Actual rows | Difference | Status |
|---|---|---|---:|---:|---:|---|
| DEV | JINJA_CONDITIONALS | VIEW | 5000 | 5000 | 0 | PASS |
| DEV | JINJA_EXPRESSIONS | VIEW | 1000 | 1000 | 0 | PASS |
| DEV | JINJA_LOOPS | VIEW | 4 | 4 | 0 | PASS |
| DEV | JINJA_VARIABLES | VIEW | 5000 | 5000 | 0 | PASS |
| DEV | JINJA_WHITESPACE | VIEW | 4 | 4 | 0 | PASS |
| DEV | PAYMENT_METHOD_PIVOT | VIEW | 5000 | 5000 | 0 | PASS |
| DEV | PURCHASE_CURRENCY_CONVERSION | VIEW | 5000 | 5000 | 0 | PASS |
| DEV | RECENT_PURCHASES | VIEW | 108 | 108 | 0 | PASS |
| PROD | RECENT_PURCHASES | VIEW | 5000 | 5000 | 0 | PASS |

All nine deployed relations are ordinary SQL views, not Snowflake materialized views. The recent development view is reconciled dynamically against the matching source date scope.

### Cross-model financial reconciliation

| Relation | Scope | Records | Total USD | Reconciliation difference (cents) |
|---|---|---:|---:|---:|
| DEV.JINJA_CONDITIONALS | FULL | 5000 | 138534.00 | 0.00 |
| DEV.JINJA_VARIABLES | FULL | 5000 | 138534.00 | 0.00 |
| DEV.PAYMENT_METHOD_PIVOT | FULL | 5000 | 138534.00 | 0.00 |
| DEV.PURCHASE_CURRENCY_CONVERSION | FULL | 5000 | 138534.00 | 0.00 |
| DEV.RECENT_PURCHASES | RECENT | 108 | 3133.92 | 0.00 |
| PROD.RECENT_PURCHASES | FULL | 5000 | 138534.00 | 0.00 |
| RAW_PAYMENTS | FULL | 6500 | 138534.00 | 0.00 |
| RAW_PURCHASES | FULL | 5000 | 138534.00 | 0.00 |

![Combined dbt regression status](images/macros_regression_summary.png)

### Validation activity summary

| Substep | Activities | Passed |
|---|---:|---:|
| 6.2 — Currency macro registration | 2 | 2 |
| 6.3 — Currency conversion model compilation and execution | 11 | 11 |
| 6.4 — Date-filter macro registration | 2 | 2 |
| 6.5 — Environment-specific compilation, execution and validation | 15 | 15 |
| 6.6 — Override, validation and restoration | 12 | 12 |
| 6.7 — Combined regression | 10 | 10 |
| **Total** | **52** | **52** |

These are reported validation activities, not 52 individual dbt data tests. The 16-test regression suite counts as one validation activity.

## Reproduction and validation scripts

From the nested dbt project, with the virtual environment active:

```powershell
dbt parse --no-partial-parse
dbt compile --select purchase_currency_conversion --target dev
dbt run --select purchase_currency_conversion --target dev
dbt compile --select recent_purchases --target dev
dbt compile --select recent_purchases --target prod
dbt run --select recent_purchases --target dev
dbt run --select recent_purchases --target prod
dbt compile --target dev
dbt run --target dev
dbt test --select source:raw --target dev
```

Inspect the relevant target/compiled files after each compile; subsequent compiles overwrite them. To reproduce the override, temporarily supply days=7 in recent_purchases.sql, compile and execute the development model, run the seven-day-specific validation blocks, and restore and redeploy the default.

The corresponding Snowflake queries are retained in the local repository at `validations/validate_jinja_macros.sql`. Blocks intended for the seven-day configuration must be run while that temporary version is deployed; they are not simultaneous assertions about the restored three-day view. Saved validation comments use descriptive labels immediately above their SQL without the VALIDATION: prefix.

## Findings and technical lessons

- Macros centralize repetitive SQL logic and expose configurable parameters with defaults.
- The currency conversion macro generates arithmetic expressions at compile time; Snowflake computes their numeric values when the view is queried.
- target.name is evaluated during Jinja compilation, and no development-only predicate is emitted for prod. The date offset is also computed at compile time, while CURRENT_DATE and DATEADD are evaluated at SQL runtime.
- Including the current calendar date and using 1 - days avoids an off-by-one error in an inclusive BETWEEN filter. These are date windows, not elapsed 24-hour periods.
- Production preserves full history; development output is smaller. No warehouse compute-cost or scan-byte reduction was measured.
- Default and overridden arguments were successfully validated; the approved default was restored.
- All eight development models and the single production view passed count reconciliation; all 16 source tests passed; all financial reconciliation differences were zero for the correct scopes.
- The two required macros with arguments, defaults and model usage directly address the 8 XP rubric component.
- The next step is project variables and CLI overrides. The source examples and compiled SQL in this document are transcribed from the model instructions and actual user-submitted validation output; exact artifact byte sizes are those reported by dbt/PowerShell, not the Markdown code block sizes.
