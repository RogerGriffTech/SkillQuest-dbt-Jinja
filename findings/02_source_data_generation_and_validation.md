# 02 — Source Data Generation and Validation

## 1. Objective
Prepare reproducible synthetic GamerData marketplace data for Jinja syntax, payment pivots, reusable macros, development filters and configurable reporting.

## 2. Source data design

| Table | Grain | Rows | Primary key | Foreign key |
|---|---|---:|---|---|
| PLAYERS | Player account | 1,000 | player_id | — |
| PURCHASES | Marketplace purchase | 5,000 | purchase_id | player_id |
| PAYMENTS | Payment transaction | 6,500 | payment_id | purchase_id |

![Source relationships](images/source_data_relationships.png)

Both relationships are one-to-many. The synthetic business rule restricts each purchase to one or two payments, with distinct methods for split payments. All payments are completed. Both membership types may purchase any product category. Monetary values are positive integer cents.

## 3. Synthetic data generation
`src/generate_source_data.py` uses Python's standard library, seed 42 and reference date 2026-12-29. It generates three CSV files in the ignored `data/` directory. The reference date is configurable; the validation baseline is fixed to the confirmed generation date. Historical and recent purchases are deliberately included to support variable and development-filter exercises.

![Ingestion architecture](images/source_ingestion_architecture.png)

### Player distributions

![Countries](images/player_country_distribution.png)

| Country | Players |
|---|---:|
| USA | 300 |
| United Kingdom | 132 |
| Canada | 108 |
| Japan | 95 |
| Germany | 74 |
| Mexico | 64 |
| France | 61 |
| Australia | 58 |
| Brazil | 57 |
| South Korea | 51 |

![Membership](images/account_type_distribution.png)

FREE: 800 (80%); PREMIUM: 200 (20%).

### Purchase and payment distributions

![Products](images/product_type_distribution.png)

| Product | Target | Actual count | Actual share |
|---|---:|---:|---:|
| game | 40% | 1,994 | 39.88% |
| in_game_item | 25% | 1,260 | 25.20% |
| dlc | 25% | 1,249 | 24.98% |
| subscription | 10% | 497 | 9.94% |

![Payment methods](images/payment_method_distribution.png)

| Method | Target | Actual count | Actual share |
|---|---:|---:|---:|
| paypal | 35% | 2,129 | 32.75% |
| credit_card | 25% | 1,689 | 25.98% |
| debit_card | 20% | 1,365 | 21.00% |
| gift_card | 12% | 798 | 12.28% |
| digital_wallet | 8% | 519 | 7.98% |

Weighted random selection does not guarantee exact proportions. Selecting a distinct second payment method also changes the conditional distribution.

![Split payments](images/split_payment_distribution.png)

## 4. Local validation
`validations/validate_source_data.py`: 33 passed, 0 failed.

| Check | Actual result |
|---|---|
| Record counts (three checks) | 1,000 / 5,000 / 6,500 |
| Duplicate primary keys (three) | 0 each |
| Missing required fields (three) | 0 each |
| Orphaned purchases and payments (two) | 0 each |
| Invalid account types, product types, payment methods, non-completed payments, non-positive purchase and payment amounts (six) | 0 each |
| FREE and PREMIUM counts (two) | 800 / 200 |
| Purchases before signup, payment date discrepancies, future purchases, signups and payments (five) | 0 each |
| Purchase/payment discrepancies, purchases without payments (two) | 0 each |
| Single and split-payment purchase counts (two) | 3,500 / 1,500 |
| Invalid payment counts, duplicate split methods, aggregate financial difference (three) | 0 each |
| Historical and recent coverage minimums (two) | 874 / 154; both >=100 |

## 5. Snowflake RAW provisioning
`snowflake/create_raw_tables.sql` provisions PLAYERS, PURCHASES and PAYMENTS in GAMERDATA.RAW using GAMERDATA_ROLE and GAMERDATA_WH. All 17 columns are NOT NULL; dates use DATE, monetary amounts NUMBER(12,0), and identifiers/text use VARCHAR. Three primary keys and two foreign keys were verified. Standard Snowflake table PK/FK constraints are informational, so independent checks are necessary.

Five provisioning validations passed: table existence, column definitions, primary keys, foreign keys and initial empty counts.

## 6. Source ingestion
`src/load_src_data.py` uses the Snowflake Python Connector and the existing dbt dev profile, with credentials supplied via environment variable. It checks local files and empty target tables, uploads compressed CSV files with PUT to internal table stages, and uses COPY INTO with header skipping, date parsing, ABORT_STATEMENT and PURGE. It verifies loaded counts and errors for each table.

| Table | Parsed | Loaded | Errors |
|---|---:|---:|---:|
| PLAYERS | 1,000 | 1,000 | 0 |
| PURCHASES | 5,000 | 5,000 | 0 |
| PAYMENTS | 6,500 | 6,500 | 0 |
| Total | 12,500 | 12,500 | 0 |

The multi-table load is not atomic; partial failures require investigation before retrying. The empty-table guard prevents blindly appending to populated tables.

## 7. Troubleshooting
The first upload failed because `Path.as_uri()` encoded the space in the project directory as `%20`, which the connector treated as part of the filename. The correction was:

```python
file_uri = f"file://{file_path.as_posix()}"
```

The quoted PUT URI preserved the actual space. The retry confirmed empty tables and loaded all 12,500 records without errors. A connector FutureWarning about session logout behavior did not prevent successful execution.

## 8. Snowflake source validation
`validations/validate_source_data.sql`: all 14 queries matched expected results.

| Validation | Actual result |
|---|---|
| Record counts | 1,000 / 5,000 / 6,500 |
| Primary key uniqueness | 0 duplicates in each table |
| Required field completeness | 0 invalid records in each table |
| Referential integrity | 0 orphaned purchases and payments |
| Business rule compliance | 0 violations across six rules |
| Chronological integrity | 0 violations across five checks |
| Purchase-level reconciliation | 5,000 purchases; 0 missing payments; 0 discrepancies |
| Split-payment integrity | 3,500 single; 1,500 split; 0 invalid counts or duplicate methods |
| Aggregate reconciliation | 13,853,400 cents each; difference 0 |
| Account distribution | 800 FREE; 200 PREMIUM |
| Country distribution | All ten counts match local baseline |
| Product distribution | All four counts match local baseline |
| Payment distribution | All five counts match local baseline |
| Date coverage | 2025-01-09 to 2026-12-29; 874 historical; 154 recent |

![Date coverage](images/purchase_date_coverage.png)

The remaining 3,972 purchases are in 2026 excluding the latest three calendar days. Date checks use the fixed generation reference date.

## 9. Financial reconciliation

![Financial reconciliation](images/financial_reconciliation.png)

| Metric | Local CSV | Snowflake | Difference |
|---|---:|---:|---:|
| Purchase cents | 13,853,400 | 13,853,400 | 0 |
| Payment cents | 13,853,400 | 13,853,400 | 0 |

Each total equals $138,534.00. Purchase-level discrepancies and purchases without payments are both zero. Aggregate and integrity checks provide strong evidence of successful ingestion, but do not establish exact row-by-row equality.

## 10. dbt source configuration
`gamerdata/models/sources.yml` registers three sources under the logical name `raw`, with database GAMERDATA and schema RAW. Both dev and prod use these sources while writing models to separate target schemas.

```sql
SELECT * FROM {{ source('raw', 'payments') }}
```

The expected resolved relation is `GAMERDATA.RAW.PAYMENTS`. This illustrates source resolution; model compilation will be captured during the Jinja exercises. Source freshness is not configured for the static initial dataset.

![dbt source lineage](images/dbt_source_lineage.png)

## 11. dbt tests
Environment: dbt Core 1.12.8, dbt-snowflake 1.12.6, four threads, dev target.

| Test | Players | Purchases | Payments | Total |
|---|---:|---:|---:|---:|
| unique | 1 | 1 | 1 | 3 |
| not_null | 1 | 3 | 3 | 7 |
| accepted_values | 1 | 1 | 2 | 4 |
| relationships | 0 | 1 | 1 | 2 |
| Total | 3 | 6 | 7 | 16 |

All four configuration validation activities passed: parse, source discovery, test discovery and test execution. The unused `models.gamerdata` configuration warning is expected before models exist.

```text
Found 16 data tests, 3 sources, 568 macros
Finished running 16 data tests in 3.58 seconds
Done. PASS=16 WARN=0 ERROR=0 SKIP=0 NO-OP=0 REUSED=0 TOTAL=16
```

## 12. Key findings

![Validation summary](images/source_validation_summary.png)

The 72 successful validation activities comprise 33 local checks, five provisioning validations, 14 Snowflake queries, four dbt configuration activities and 16 dbt tests. This is an activity count, not a count of distinct data quality rules; the dbt execution activity overlaps the individual tests. The initial failed ingestion attempt is excluded and documented above.

The validated sources are ready for Jinja model development. Integer cents preserve exact financial reconciliation; split payments provide meaningful pivot cases; historical and recent records support date-filter exercises. The project now has repeatable ingestion and source tests, with no credentials or generated CSV files required in version control.
