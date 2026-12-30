USE ROLE GAMERDATA_ROLE;
USE WAREHOUSE GAMERDATA_WH;
USE DATABASE GAMERDATA;
USE SCHEMA DBT_DEV;

-- Currency conversion view existence
SELECT
    table_catalog,
    table_schema,
    table_name,
    table_type
FROM GAMERDATA.INFORMATION_SCHEMA.TABLES
WHERE table_schema = 'DBT_DEV'
    AND table_name = 'PURCHASE_CURRENCY_CONVERSION';

-- Currency conversion sample records
SELECT
    purchase_id,
    purchase_amount_cents,
    purchase_amount_dollars,
    purchase_amount_dollars_rounded,
    purchase_amount_dollars_extended
FROM GAMERDATA.DBT_DEV.PURCHASE_CURRENCY_CONVERSION
ORDER BY purchase_id
LIMIT 10;

-- Currency conversion model column definitions
SELECT
    ordinal_position,
    column_name,
    data_type,
    numeric_precision,
    numeric_scale
FROM GAMERDATA.INFORMATION_SCHEMA.COLUMNS
WHERE table_schema = 'DBT_DEV'
    AND table_name = 'PURCHASE_CURRENCY_CONVERSION'
ORDER BY ordinal_position;

-- Currency conversion model record count reconciliation
WITH source_counts AS (
    SELECT COUNT(*) AS source_records
    FROM GAMERDATA.RAW.PURCHASES
),
model_counts AS (
    SELECT
        COUNT(*) AS model_records,
        COUNT(DISTINCT purchase_id) AS unique_purchases,
        COUNT(purchase_id) - COUNT(DISTINCT purchase_id)
            AS duplicate_purchase_ids,
        COUNT(*) - COUNT(purchase_id)
            AS null_purchase_ids
    FROM GAMERDATA.DBT_DEV.PURCHASE_CURRENCY_CONVERSION
)
SELECT
    s.source_records,
    m.model_records,
    m.model_records - s.source_records AS difference,
    m.unique_purchases,
    m.duplicate_purchase_ids,
    m.null_purchase_ids
FROM source_counts s
CROSS JOIN model_counts m;

-- Currency conversion calculation accuracy
SELECT
    COUNT(*) AS purchases_validated,
    SUM(IFF(
        purchase_amount_dollars * 100
            IS DISTINCT FROM purchase_amount_cents,
        1, 0
    )) AS default_scale_mismatches,
    SUM(IFF(
        purchase_amount_dollars_rounded
            IS DISTINCT FROM FLOOR(
                (purchase_amount_cents + 50) / 100.0
            ),
        1, 0
    )) AS scale_zero_mismatches,
    SUM(IFF(
        purchase_amount_dollars_extended * 100
            IS DISTINCT FROM purchase_amount_cents,
        1, 0
    )) AS scale_three_mismatches,
    SUM(IFF(
        purchase_amount_dollars IS NULL
        OR purchase_amount_dollars_rounded IS NULL
        OR purchase_amount_dollars_extended IS NULL,
        1, 0
    )) AS rows_with_null_values
FROM GAMERDATA.DBT_DEV.PURCHASE_CURRENCY_CONVERSION;

-- Source-to-model financial reconciliation
SELECT
    COUNT(s.purchase_id) AS source_purchases,
    COUNT(m.purchase_id) AS model_purchases,
    SUM(IFF(
        m.purchase_id IS NULL, 1, 0
    )) AS missing_purchases,
    SUM(IFF(
        s.purchase_id IS NULL, 1, 0
    )) AS unexpected_purchases,
    SUM(IFF(
        s.purchase_amount_cents
            IS DISTINCT FROM m.purchase_amount_cents,
        1, 0
    )) AS source_amount_mismatches,
    SUM(IFF(
        s.purchase_amount_cents
            IS DISTINCT FROM m.purchase_amount_dollars * 100,
        1, 0
    )) AS converted_amount_mismatches
FROM GAMERDATA.RAW.PURCHASES s
FULL OUTER JOIN GAMERDATA.DBT_DEV.PURCHASE_CURRENCY_CONVERSION m
    ON s.purchase_id = m.purchase_id;

-- Aggregate currency precision comparison
SELECT
    COUNT(*) AS purchase_count,
    SUM(purchase_amount_cents) AS total_amount_cents,

    SUM(purchase_amount_dollars)
        AS total_default_scale,

    SUM(purchase_amount_dollars_rounded)
        AS total_scale_zero,

    SUM(purchase_amount_dollars_extended)
        AS total_scale_three,

    SUM(purchase_amount_dollars_rounded)
        - SUM(purchase_amount_dollars)
        AS whole_dollar_rounding_difference,

    SUM(purchase_amount_dollars_extended)
        - SUM(purchase_amount_dollars)
        AS extended_precision_difference

FROM GAMERDATA.DBT_DEV.PURCHASE_CURRENCY_CONVERSION;

-- Development and production view existence
SELECT
    table_catalog,
    table_schema,
    table_name,
    table_type
FROM GAMERDATA.INFORMATION_SCHEMA.TABLES
WHERE table_schema IN ('DBT_DEV', 'DBT_PROD')
    AND table_name = 'RECENT_PURCHASES'
ORDER BY table_schema;

-- Current development date window
SELECT
    CURRENT_DATE() AS current_date_value,
    DATEADD(day, -2, CURRENT_DATE()) AS expected_start_date,
    CURRENT_DATE() AS expected_end_date,
    DATEDIFF(
        day,
        DATEADD(day, -2, CURRENT_DATE()),
        CURRENT_DATE()
    ) + 1 AS calendar_days;

-- Development recent purchase sample records
SELECT
    purchase_id,
    player_id,
    purchase_date,
    purchase_amount_cents,
    purchase_amount_dollars
FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES
ORDER BY purchase_date DESC, purchase_id
LIMIT 10;

-- Environment record counts and date coverage
SELECT
    'RAW' AS environment,
    COUNT(*) AS purchase_count,
    COUNT(DISTINCT purchase_id) AS unique_purchases,
    COUNT(DISTINCT purchase_date) AS distinct_purchase_dates,
    MIN(purchase_date) AS earliest_purchase_date,
    MAX(purchase_date) AS latest_purchase_date
FROM GAMERDATA.RAW.PURCHASES

UNION ALL

SELECT
    'DEV',
    COUNT(*),
    COUNT(DISTINCT purchase_id),
    COUNT(DISTINCT purchase_date),
    MIN(purchase_date),
    MAX(purchase_date)
FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES

UNION ALL

SELECT
    'PROD',
    COUNT(*),
    COUNT(DISTINCT purchase_id),
    COUNT(DISTINCT purchase_date),
    MIN(purchase_date),
    MAX(purchase_date)
FROM GAMERDATA.DBT_PROD.RECENT_PURCHASES;

-- Development date-filter accuracy
SELECT
    COUNT(*) AS development_purchases,
    COALESCE(SUM(IFF(
        purchase_date < DATEADD(day, -2, CURRENT_DATE()),
        1, 0
    )), 0) AS purchases_before_window,
    COALESCE(SUM(IFF(
        purchase_date > CURRENT_DATE(),
        1, 0
    )), 0) AS purchases_after_window,
    COALESCE(SUM(IFF(
        purchase_date IS NULL,
        1, 0
    )), 0) AS null_purchase_dates,
    COALESCE(SUM(IFF(
        purchase_amount_dollars * 100
            IS DISTINCT FROM purchase_amount_cents,
        1, 0
    )), 0) AS currency_conversion_mismatches
FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES;

-- Environment-specific source reconciliation
WITH expected_purchases AS (
    SELECT
        'DEV' AS environment,
        purchase_id,
        purchase_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date BETWEEN
        DATEADD(day, -2, CURRENT_DATE())
        AND CURRENT_DATE()

    UNION ALL

    SELECT
        'PROD',
        purchase_id,
        purchase_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
),
actual_purchases AS (
    SELECT
        'DEV' AS environment,
        purchase_id,
        purchase_amount_cents,
        purchase_amount_dollars
    FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES

    UNION ALL

    SELECT
        'PROD',
        purchase_id,
        purchase_amount_cents,
        purchase_amount_dollars
    FROM GAMERDATA.DBT_PROD.RECENT_PURCHASES
)
SELECT
    COALESCE(e.environment, a.environment) AS environment,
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
    ON e.environment = a.environment
    AND e.purchase_id = a.purchase_id
GROUP BY COALESCE(e.environment, a.environment)
ORDER BY environment;

-- Environment financial comparison and data reduction
WITH environment_totals AS (
    SELECT
        'DEV' AS environment,
        COUNT(*) AS purchase_count,
        COALESCE(SUM(purchase_amount_cents), 0)
            AS total_amount_cents,
        COALESCE(SUM(purchase_amount_dollars), 0)
            AS total_amount_dollars
    FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES

    UNION ALL

    SELECT
        'PROD',
        COUNT(*),
        SUM(purchase_amount_cents),
        SUM(purchase_amount_dollars)
    FROM GAMERDATA.DBT_PROD.RECENT_PURCHASES
)
SELECT
    environment,
    purchase_count,
    total_amount_cents,
    total_amount_dollars,
    ROUND(
        purchase_count * 100.0
        / MAX(purchase_count) OVER (),
        2
    ) AS percentage_of_full_dataset,
    ROUND(
        100 - (
            purchase_count * 100.0
            / MAX(purchase_count) OVER ()
        ),
        2
    ) AS data_reduction_percentage
FROM environment_totals
ORDER BY environment;

-- Seven-day development date coverage; execute with days=7
SELECT
    CURRENT_DATE() AS current_date_value,
    DATEADD(day, -6, CURRENT_DATE()) AS expected_start_date,
    CURRENT_DATE() AS expected_end_date,
    COUNT(*) AS purchase_count,
    COUNT(DISTINCT purchase_id) AS unique_purchases,
    COUNT(DISTINCT purchase_date) AS distinct_purchase_dates,
    MIN(purchase_date) AS earliest_purchase_date,
    MAX(purchase_date) AS latest_purchase_date
FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES;

-- Seven-day development filter accuracy; execute with days=7
SELECT
    COUNT(*) AS development_purchases,
    COALESCE(SUM(IFF(
        purchase_date < DATEADD(day, -6, CURRENT_DATE()),
        1, 0
    )), 0) AS purchases_before_window,
    COALESCE(SUM(IFF(
        purchase_date > CURRENT_DATE(),
        1, 0
    )), 0) AS purchases_after_window,
    COALESCE(SUM(IFF(
        purchase_date IS NULL,
        1, 0
    )), 0) AS null_purchase_dates,
    COALESCE(SUM(IFF(
        purchase_amount_dollars * 100
            IS DISTINCT FROM purchase_amount_cents,
        1, 0
    )), 0) AS currency_conversion_mismatches
FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES;

-- Seven-day source-to-model reconciliation; execute with days=7
WITH expected_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date BETWEEN
        DATEADD(day, -6, CURRENT_DATE())
        AND CURRENT_DATE()
),
actual_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents,
        purchase_amount_dollars
    FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES
)
SELECT
    COUNT(e.purchase_id) AS expected_records,
    COUNT(a.purchase_id) AS actual_records,
    COALESCE(SUM(IFF(
        a.purchase_id IS NULL, 1, 0
    )), 0) AS missing_purchases,
    COALESCE(SUM(IFF(
        e.purchase_id IS NULL, 1, 0
    )), 0) AS unexpected_purchases,
    COALESCE(SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_cents,
        1, 0
    )), 0) AS amount_mismatches,
    COALESCE(SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_dollars * 100,
        1, 0
    )), 0) AS conversion_mismatches
FROM expected_purchases e
FULL OUTER JOIN actual_purchases a
    ON e.purchase_id = a.purchase_id;

-- Default versus overridden date window comparison; execute with days=7
WITH window_totals AS (
    SELECT
        'DEFAULT_3_DAYS' AS scenario,
        COUNT(*) AS purchase_count,
        COALESCE(SUM(purchase_amount_cents), 0)
            AS total_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date BETWEEN
        DATEADD(day, -2, CURRENT_DATE())
        AND CURRENT_DATE()

    UNION ALL

    SELECT
        'OVERRIDE_7_DAYS',
        COUNT(*),
        COALESCE(SUM(purchase_amount_cents), 0)
    FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES

    UNION ALL

    SELECT
        'PRODUCTION_UNRESTRICTED',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.DBT_PROD.RECENT_PURCHASES
)
SELECT
    scenario,
    purchase_count,
    total_amount_cents,
    ROUND(total_amount_cents / 100.0, 2)
        AS total_amount_dollars,
    ROUND(
        purchase_count * 100.0
        / MAX(purchase_count) OVER (),
        2
    ) AS percentage_of_full_dataset,
    ROUND(
        100 - (
            purchase_count * 100.0
            / MAX(purchase_count) OVER ()
        ),
        2
    ) AS data_reduction_percentage
FROM window_totals
ORDER BY purchase_count, scenario;

-- Restored default date window reconciliation
WITH expected_purchases AS (
    SELECT
        purchase_id,
        purchase_amount_cents
    FROM GAMERDATA.RAW.PURCHASES
    WHERE purchase_date BETWEEN
        DATEADD(day, -2, CURRENT_DATE())
        AND CURRENT_DATE()
),
actual_purchases AS (
    SELECT
        purchase_id,
        purchase_date,
        purchase_amount_cents,
        purchase_amount_dollars
    FROM GAMERDATA.DBT_DEV.RECENT_PURCHASES
)
SELECT
    COUNT(e.purchase_id) AS expected_records,
    COUNT(a.purchase_id) AS actual_records,
    COUNT(DISTINCT a.purchase_id) AS unique_purchases,
    MIN(a.purchase_date) AS earliest_purchase_date,
    MAX(a.purchase_date) AS latest_purchase_date,
    COALESCE(SUM(a.purchase_amount_dollars), 0)
        AS total_amount_dollars,
    COALESCE(SUM(IFF(
        a.purchase_id IS NULL, 1, 0
    )), 0) AS missing_purchases,
    COALESCE(SUM(IFF(
        e.purchase_id IS NULL, 1, 0
    )), 0) AS unexpected_purchases,
    COALESCE(SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_cents,
        1, 0
    )), 0) AS amount_mismatches,
    COALESCE(SUM(IFF(
        e.purchase_amount_cents
            IS DISTINCT FROM a.purchase_amount_dollars * 100,
        1, 0
    )), 0) AS conversion_mismatches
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
        )), 0) AS recent_amount_cents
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
    m.total_amount_cents - IFF(
        m.data_scope = 'RECENT',
        s.recent_amount_cents,
        s.full_amount_cents
    ) AS reconciliation_difference_cents
FROM model_totals m
CROSS JOIN source_totals s
ORDER BY m.relation_name;