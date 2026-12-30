USE ROLE GAMERDATA_ROLE;
USE WAREHOUSE GAMERDATA_WH;
USE DATABASE GAMERDATA;
USE SCHEMA DBT_DEV;

-- Purchase reporting view existence
SELECT
    table_catalog,
    table_schema,
    table_name,
    table_type
FROM GAMERDATA.INFORMATION_SCHEMA.TABLES
WHERE table_schema = 'DBT_DEV'
    AND table_name = 'PURCHASE_REPORTING';

-- Fallback reporting sample records
SELECT
    purchase_id,
    player_id,
    purchase_date,
    purchase_amount_cents,
    purchase_amount_dollars,
    reporting_start_date
FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
ORDER BY purchase_date, purchase_id
LIMIT 10;

-- Fallback reporting date coverage and configuration consistency
SELECT
    COUNT(*) AS purchase_count,
    COUNT(DISTINCT purchase_id) AS unique_purchases,
    COUNT(DISTINCT reporting_start_date)
        AS distinct_reporting_start_dates,
    MIN(reporting_start_date) AS reporting_start_date,
    MIN(purchase_date) AS earliest_purchase_date,
    MAX(purchase_date) AS latest_purchase_date,
    SUM(IFF(
        purchase_date < DATE '2026-01-01',
        1, 0
    )) AS purchases_before_start_date,
    SUM(IFF(
        reporting_start_date IS DISTINCT FROM DATE '2026-01-01',
        1, 0
    )) AS reporting_date_mismatches,
    SUM(IFF(
        purchase_amount_dollars * 100
            IS DISTINCT FROM purchase_amount_cents,
        1, 0
    )) AS currency_conversion_mismatches
FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING;

-- Fallback source-to-model reconciliation
WITH expected_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date >= DATE '2026-01-01'
),
actual_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents,
        purchase_amount_dollars
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
)
SELECT
    COUNT(e.purchase_id) AS expected_records,
    COUNT(a.purchase_id) AS actual_records,
    SUM(IFF(
        a.purchase_id IS NULL, 1, 0
    )) AS missing_purchases,
    SUM(IFF(
        e.purchase_id IS NULL, 1, 0
    )) AS unexpected_purchases,
    SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_cents,
        1, 0
    )) AS amount_mismatches,
    SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_dollars * 100,
        1, 0
    )) AS conversion_mismatches
FROM expected_purchases e
FULL OUTER JOIN actual_purchases a
    ON e.purchase_id = a.purchase_id;

-- Fallback financial and dataset coverage
WITH source_totals AS (
    SELECT
        COUNT(*) AS total_source_purchases,
        SUM(purchase_amount_cents) AS total_source_amount_cents,
        SUM(IFF(
            purchase_date >= DATE '2026-01-01',
            purchase_amount_cents,
            0
        )) AS expected_reporting_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
),
report_totals AS (
    SELECT
        COUNT(*) AS reporting_purchases,
        SUM(purchase_amount_cents)
            AS reporting_amount_cents,
        SUM(purchase_amount_dollars)
            AS reporting_amount_dollars
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
)
SELECT
    s.total_source_purchases,
    r.reporting_purchases,
    s.total_source_purchases - r.reporting_purchases
        AS excluded_purchases,
    ROUND(
        r.reporting_purchases * 100.0
        / s.total_source_purchases,
        2
    ) AS dataset_coverage_percentage,
    ROUND(
        s.total_source_amount_cents / 100.0,
        2
    ) AS total_source_revenue,
    r.reporting_amount_dollars AS reporting_revenue,
    r.reporting_amount_cents - s.expected_reporting_amount_cents
        AS reconciliation_difference_cents
FROM source_totals s
CROSS JOIN report_totals r;

-- Project-configured reporting sample records
SELECT
    purchase_id,
    player_id,
    purchase_date,
    purchase_amount_cents,
    purchase_amount_dollars,
    reporting_start_date
FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
ORDER BY purchase_date, purchase_id
LIMIT 10;

-- Project-configured date coverage and configuration consistency
SELECT
    COUNT(*) AS purchase_count,
    COUNT(DISTINCT purchase_id) AS unique_purchases,
    COUNT(DISTINCT reporting_start_date)
        AS distinct_reporting_start_dates,
    MIN(reporting_start_date) AS reporting_start_date,
    MIN(purchase_date) AS earliest_purchase_date,
    MAX(purchase_date) AS latest_purchase_date,
    SUM(IFF(
        purchase_date < DATE '2026-04-01',
        1, 0
    )) AS purchases_before_start_date,
    SUM(IFF(
        reporting_start_date IS DISTINCT FROM DATE '2026-04-01',
        1, 0
    )) AS reporting_date_mismatches,
    SUM(IFF(
        purchase_amount_dollars * 100
            IS DISTINCT FROM purchase_amount_cents,
        1, 0
    )) AS currency_conversion_mismatches
FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING;

-- Project-configured source-to-model reconciliation
WITH expected_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date >= DATE '2026-04-01'
),
actual_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents,
        purchase_amount_dollars
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
)
SELECT
    COUNT(e.purchase_id) AS expected_records,
    COUNT(a.purchase_id) AS actual_records,
    SUM(IFF(
        a.purchase_id IS NULL, 1, 0
    )) AS missing_purchases,
    SUM(IFF(
        e.purchase_id IS NULL, 1, 0
    )) AS unexpected_purchases,
    SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_cents,
        1, 0
    )) AS amount_mismatches,
    SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_dollars * 100,
        1, 0
    )) AS conversion_mismatches
FROM expected_purchases e
FULL OUTER JOIN actual_purchases a
    ON e.purchase_id = a.purchase_id;

-- Fallback versus project-configured reporting comparison
WITH reporting_totals AS (
    SELECT
        'FULL_SOURCE' AS scenario,
        COUNT(*) AS purchase_count,
        SUM(purchase_amount_cents) AS total_amount_cents
    FROM GAMERDATA.RAW.PURCHASES

    UNION ALL

    SELECT
        'MODEL_FALLBACK',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date >= DATE '2026-01-01'

    UNION ALL

    SELECT
        'PROJECT_VARIABLE',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
)
SELECT
    scenario,
    purchase_count,
    total_amount_cents,
    ROUND(total_amount_cents / 100.0, 2)
        AS reporting_revenue,
    MAX(purchase_count) OVER () - purchase_count
        AS excluded_purchases,
    ROUND(
        purchase_count * 100.0
        / MAX(purchase_count) OVER (),
        2
    ) AS dataset_coverage_percentage,
    ROUND(
        total_amount_cents * 100.0
        / MAX(total_amount_cents) OVER (),
        2
    ) AS revenue_coverage_percentage
FROM reporting_totals
ORDER BY purchase_count DESC;

-- CLI-overridden reporting sample records
SELECT
    purchase_id,
    player_id,
    purchase_date,
    purchase_amount_cents,
    purchase_amount_dollars,
    reporting_start_date
FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
ORDER BY purchase_date, purchase_id
LIMIT 10;

-- CLI-overridden date coverage and configuration consistency
SELECT
    COUNT(*) AS purchase_count,
    COUNT(DISTINCT purchase_id) AS unique_purchases,
    COUNT(DISTINCT reporting_start_date)
        AS distinct_reporting_start_dates,
    MIN(reporting_start_date) AS reporting_start_date,
    MIN(purchase_date) AS earliest_purchase_date,
    MAX(purchase_date) AS latest_purchase_date,
    SUM(IFF(
        purchase_date < DATE '2026-07-01',
        1, 0
    )) AS purchases_before_start_date,
    SUM(IFF(
        reporting_start_date IS DISTINCT FROM DATE '2026-07-01',
        1, 0
    )) AS reporting_date_mismatches,
    SUM(IFF(
        purchase_amount_dollars * 100
            IS DISTINCT FROM purchase_amount_cents,
        1, 0
    )) AS currency_conversion_mismatches
FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING;

-- CLI-overridden source-to-model reconciliation
WITH expected_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date >= DATE '2026-07-01'
),
actual_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents,
        purchase_amount_dollars
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
)
SELECT
    COUNT(e.purchase_id) AS expected_records,
    COUNT(a.purchase_id) AS actual_records,
    SUM(IFF(
        a.purchase_id IS NULL, 1, 0
    )) AS missing_purchases,
    SUM(IFF(
        e.purchase_id IS NULL, 1, 0
    )) AS unexpected_purchases,
    SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_cents,
        1, 0
    )) AS amount_mismatches,
    SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_dollars * 100,
        1, 0
    )) AS conversion_mismatches
FROM expected_purchases e
FULL OUTER JOIN actual_purchases a
    ON e.purchase_id = a.purchase_id;

-- Complete variable precedence reporting comparison
WITH reporting_totals AS (
    SELECT
        'FULL_SOURCE' AS scenario,
        COUNT(*) AS purchase_count,
        SUM(purchase_amount_cents) AS total_amount_cents
    FROM GAMERDATA.RAW.PURCHASES

    UNION ALL

    SELECT
        'MODEL_FALLBACK',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date >= DATE '2026-01-01'

    UNION ALL

    SELECT
        'PROJECT_VARIABLE',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date >= DATE '2026-04-01'

    UNION ALL

    SELECT
        'CLI_OVERRIDE',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
)
SELECT
    scenario,
    purchase_count,
    total_amount_cents,
    ROUND(total_amount_cents / 100.0, 2)
        AS reporting_revenue,
    MAX(purchase_count) OVER () - purchase_count
        AS excluded_purchases,
    ROUND(
        purchase_count * 100.0
        / MAX(purchase_count) OVER (),
        2
    ) AS dataset_coverage_percentage,
    ROUND(
        total_amount_cents * 100.0
        / MAX(total_amount_cents) OVER (),
        2
    ) AS revenue_coverage_percentage
FROM reporting_totals
ORDER BY purchase_count DESC;

-- CLI override non-persistence after execution without --vars
SELECT
    COUNT(*) AS purchase_count,
    COUNT(DISTINCT purchase_id) AS unique_purchases,
    COUNT(DISTINCT reporting_start_date)
        AS distinct_reporting_start_dates,
    MIN(reporting_start_date) AS reporting_start_date,
    MIN(purchase_date) AS earliest_purchase_date,
    MAX(purchase_date) AS latest_purchase_date,
    SUM(purchase_amount_dollars) AS reporting_revenue,
    SUM(IFF(
        reporting_start_date IS DISTINCT FROM DATE '2026-04-01',
        1, 0
    )) AS reporting_date_mismatches,
    SUM(IFF(
        purchase_date < DATE '2026-04-01',
        1, 0
    )) AS purchases_before_start_date
FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING;

-- Restored January 1 reporting baseline reconciliation
WITH expected_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date >= DATE '2026-01-01'
),
actual_purchases AS (
    SELECT
        purchase_id,
        purchase_date,
        purchase_amount_cents,
        purchase_amount_dollars,
        reporting_start_date
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING
)
SELECT
    COUNT(e.purchase_id) AS expected_records,
    COUNT(a.purchase_id) AS actual_records,
    COUNT(DISTINCT a.purchase_id) AS unique_purchases,
    COUNT(DISTINCT a.reporting_start_date)
        AS distinct_reporting_start_dates,
    MIN(a.reporting_start_date) AS reporting_start_date,
    MIN(a.purchase_date) AS earliest_purchase_date,
    MAX(a.purchase_date) AS latest_purchase_date,
    SUM(a.purchase_amount_dollars) AS reporting_revenue,
    SUM(IFF(
        a.purchase_id IS NULL, 1, 0
    )) AS missing_purchases,
    SUM(IFF(
        e.purchase_id IS NULL, 1, 0
    )) AS unexpected_purchases,
    SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_cents,
        1, 0
    )) AS amount_mismatches,
    SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_dollars * 100,
        1, 0
    )) AS conversion_mismatches,
    SUM(IFF(
        a.reporting_start_date IS DISTINCT FROM DATE '2026-01-01',
        1, 0
    )) AS reporting_date_mismatches
FROM expected_purchases e
FULL OUTER JOIN actual_purchases a
    ON e.purchase_id = a.purchase_id;

-- Final development and production view inventory
SELECT
    table_schema,
    table_name,
    table_type
FROM GAMERDATA.INFORMATION_SCHEMA.TABLES
WHERE table_schema IN ('DBT_DEV', 'DBT_PROD')
ORDER BY table_schema, table_name;

-- Final model record count reconciliation
WITH model_counts AS (
    SELECT
        'DEV' AS environment,
        'JINJA_CONDITIONALS' AS model_name,
        5000 AS expected_records,
        COUNT(*) AS actual_records
    FROM GAMERDATA.DBT_DEV.JINJA_CONDITIONALS

    UNION ALL

    SELECT 'DEV', 'JINJA_EXPRESSIONS', 1000, COUNT(*)
    FROM GAMERDATA.DBT_DEV.JINJA_EXPRESSIONS

    UNION ALL

    SELECT 'DEV', 'JINJA_LOOPS', 4, COUNT(*)
    FROM GAMERDATA.DBT_DEV.JINJA_LOOPS

    UNION ALL

    SELECT 'DEV', 'JINJA_VARIABLES', 5000, COUNT(*)
    FROM GAMERDATA.DBT_DEV.JINJA_VARIABLES

    UNION ALL

    SELECT 'DEV', 'JINJA_WHITESPACE', 4, COUNT(*)
    FROM GAMERDATA.DBT_DEV.JINJA_WHITESPACE

    UNION ALL

    SELECT 'DEV', 'PAYMENT_METHOD_PIVOT', 5000, COUNT(*)
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT

    UNION ALL

    SELECT 'DEV', 'PURCHASE_CURRENCY_CONVERSION', 5000, COUNT(*)
    FROM GAMERDATA.DBT_DEV.PURCHASE_CURRENCY_CONVERSION

    UNION ALL

    SELECT
        'DEV',
        'RECENT_PURCHASES',
        (
            SELECT COUNT(*)
            FROM GAMERDATA.RAW.PURCHASES
            WHERE purchase_date BETWEEN
                DATEADD(day, -2, CURRENT_DATE())
                AND CURRENT_DATE()
        ),
        COUNT(*)
    FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES

    UNION ALL

    SELECT
        'DEV',
        'PURCHASE_REPORTING',
        (
            SELECT COUNT(*)
            FROM GAMERDATA.RAW.PURCHASES
            WHERE purchase_date >= DATE '2026-01-01'
        ),
        COUNT(*)
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING

    UNION ALL

    SELECT 'PROD', 'RECENT_PURCHASES', 5000, COUNT(*)
    FROM GAMERDATA.DBT_PROD.RECENT_PURCHASES
)
SELECT
    environment,
    model_name,
    expected_records,
    actual_records,
    actual_records - expected_records AS difference,
    IFF(
        actual_records = expected_records,
        'PASS',
        'FAIL'
    ) AS status
FROM model_counts
ORDER BY environment, model_name;

-- Final cross-model financial reconciliation
WITH source_totals AS (
    SELECT
        SUM(purchase_amount_cents) AS full_amount_cents,

        COALESCE(SUM(IFF(
            purchase_date BETWEEN
                DATEADD(day, -2, CURRENT_DATE())
                AND CURRENT_DATE(),
            purchase_amount_cents,
            0
        )), 0) AS recent_amount_cents,

        SUM(IFF(
            purchase_date >= DATE '2026-01-01',
            purchase_amount_cents,
            0
        )) AS reporting_amount_cents

    FROM GAMERDATA.RAW.PURCHASES
),
model_totals AS (
    SELECT
        'RAW_PURCHASES' AS relation_name,
        'FULL' AS data_scope,
        COUNT(*) AS record_count,
        SUM(purchase_amount_cents) AS total_amount_cents
    FROM GAMERDATA.RAW.PURCHASES

    UNION ALL

    SELECT
        'RAW_PAYMENTS',
        'FULL',
        COUNT(*),
        SUM(amount_cents)
    FROM GAMERDATA.RAW.PAYMENTS

    UNION ALL

    SELECT
        'DEV.JINJA_CONDITIONALS',
        'FULL',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.DBT_DEV.JINJA_CONDITIONALS

    UNION ALL

    SELECT
        'DEV.JINJA_VARIABLES',
        'FULL',
        COUNT(*),
        SUM(purchase_amount_dollars) * 100
    FROM GAMERDATA.DBT_DEV.JINJA_VARIABLES

    UNION ALL

    SELECT
        'DEV.PAYMENT_METHOD_PIVOT',
        'FULL',
        COUNT(*),
        SUM(total_amount_cents)
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT

    UNION ALL

    SELECT
        'DEV.PURCHASE_CURRENCY_CONVERSION',
        'FULL',
        COUNT(*),
        SUM(purchase_amount_dollars) * 100
    FROM GAMERDATA.DBT_DEV.PURCHASE_CURRENCY_CONVERSION

    UNION ALL

    SELECT
        'DEV.RECENT_PURCHASES',
        'RECENT',
        COUNT(*),
        COALESCE(SUM(purchase_amount_dollars), 0) * 100
    FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES

    UNION ALL

    SELECT
        'DEV.PURCHASE_REPORTING',
        'REPORTING',
        COUNT(*),
        SUM(purchase_amount_dollars) * 100
    FROM GAMERDATA.DBT_DEV.PURCHASE_REPORTING

    UNION ALL

    SELECT
        'PROD.RECENT_PURCHASES',
        'FULL',
        COUNT(*),
        SUM(purchase_amount_dollars) * 100
    FROM GAMERDATA.DBT_PROD.RECENT_PURCHASES
)
SELECT
    m.relation_name,
    m.data_scope,
    m.record_count,
    ROUND(m.total_amount_cents / 100.0, 2)
        AS total_amount_dollars,
    m.total_amount_cents -
        CASE m.data_scope
            WHEN 'FULL' THEN s.full_amount_cents
            WHEN 'RECENT' THEN s.recent_amount_cents
            WHEN 'REPORTING' THEN s.reporting_amount_cents
        END AS reconciliation_difference_cents
FROM model_totals m
CROSS JOIN source_totals s
ORDER BY m.relation_name;