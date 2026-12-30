USE ROLE GAMERDATA_ROLE;
USE WAREHOUSE GAMERDATA_WH;
USE DATABASE GAMERDATA;
USE SCHEMA DBT_DEV;

-- Payment method pivot view existence
SELECT
    table_catalog,
    table_schema,
    table_name,
    table_type
FROM GAMERDATA.INFORMATION_SCHEMA.TABLES
WHERE table_schema = 'DBT_DEV'
    AND table_name = 'PAYMENT_METHOD_PIVOT';

-- Single-payment purchase sample records
SELECT *
FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
WHERE payment_count = 1
ORDER BY purchase_id
LIMIT 10;

-- Split-payment purchase sample records
SELECT *
FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
WHERE payment_count = 2
ORDER BY purchase_id
LIMIT 10;

-- Purchase grain and primary key uniqueness
SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT purchase_id) AS unique_purchases,
    COUNT(purchase_id) - COUNT(DISTINCT purchase_id)
        AS duplicate_purchase_ids,
    COUNT(*) - COUNT(purchase_id) AS null_purchase_ids
FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT;

-- Generated model column definitions
SELECT
    ordinal_position,
    column_name,
    data_type,
    numeric_precision,
    numeric_scale
FROM GAMERDATA.INFORMATION_SCHEMA.COLUMNS
WHERE table_schema = 'DBT_DEV'
    AND table_name = 'PAYMENT_METHOD_PIVOT'
ORDER BY ordinal_position;

-- Payment count distribution
SELECT
    payment_count,
    COUNT(*) AS purchase_count,
    ROUND(
        COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (),
        2
    ) AS percentage
FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
GROUP BY payment_count
ORDER BY payment_count;

-- Payment method coverage and completeness
WITH payment_validation AS (
    SELECT
        *,
        IFF(paypal_amount_cents > 0, 1, 0)
        + IFF(credit_card_amount_cents > 0, 1, 0)
        + IFF(debit_card_amount_cents > 0, 1, 0)
        + IFF(gift_card_amount_cents > 0, 1, 0)
        + IFF(digital_wallet_amount_cents > 0, 1, 0)
            AS active_payment_methods
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
)
SELECT
    COUNT(*) AS total_purchases,
    SUM(IFF(
        payment_count <> active_payment_methods, 1, 0
    )) AS payment_method_count_mismatches,
    SUM(IFF(
        payment_count NOT IN (1, 2), 1, 0
    )) AS invalid_payment_counts,
    SUM(IFF(
        payment_count IS NULL
        OR total_amount_cents IS NULL
        OR paypal_amount_cents IS NULL
        OR credit_card_amount_cents IS NULL
        OR debit_card_amount_cents IS NULL
        OR gift_card_amount_cents IS NULL
        OR digital_wallet_amount_cents IS NULL,
        1, 0
    )) AS rows_with_null_values,
    SUM(IFF(
        total_amount_cents <= 0
        OR paypal_amount_cents < 0
        OR credit_card_amount_cents < 0
        OR debit_card_amount_cents < 0
        OR gift_card_amount_cents < 0
        OR digital_wallet_amount_cents < 0,
        1, 0
    )) AS rows_with_invalid_amounts
FROM payment_validation;

-- Purchase-level payment amount reconciliation
WITH reconciliation AS (
    SELECT
        purchase_id,
        total_amount_cents,
        paypal_amount_cents
        + credit_card_amount_cents
        + debit_card_amount_cents
        + gift_card_amount_cents
        + digital_wallet_amount_cents AS calculated_amount_cents
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
)
SELECT
    COUNT(*) AS total_purchases,
    SUM(IFF(
        total_amount_cents <> calculated_amount_cents,
        1, 0
    )) AS mismatched_purchases,
    SUM(total_amount_cents) AS total_payment_amount_cents,
    SUM(calculated_amount_cents) AS total_pivoted_amount_cents,
    SUM(ABS(
        total_amount_cents - calculated_amount_cents
    )) AS absolute_reconciliation_difference
FROM reconciliation;

-- Source-to-pivot purchase reconciliation
WITH source_payments AS (
    SELECT
        purchase_id,
        COUNT(*) AS payment_count,
        SUM(amount_cents) AS total_amount_cents
    FROM GAMERDATA.RAW.PAYMENTS
    GROUP BY purchase_id
),
pivot_payments AS (
    SELECT
        purchase_id,
        payment_count,
        total_amount_cents
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
)
SELECT
    COUNT(s.purchase_id) AS source_purchases,
    COUNT(p.purchase_id) AS pivot_purchases,
    SUM(IFF(
        p.purchase_id IS NULL, 1, 0
    )) AS missing_purchases,
    SUM(IFF(
        s.purchase_id IS NULL, 1, 0
    )) AS unexpected_purchases,
    SUM(IFF(
        s.payment_count IS DISTINCT FROM p.payment_count,
        1, 0
    )) AS payment_count_mismatches,
    SUM(IFF(
        s.total_amount_cents IS DISTINCT FROM p.total_amount_cents,
        1, 0
    )) AS payment_amount_mismatches
FROM source_payments s
FULL OUTER JOIN pivot_payments p
    ON s.purchase_id = p.purchase_id;

-- Purchase-level payment method reconciliation
WITH source_methods AS (
    SELECT
        purchase_id,
        payment_method,
        SUM(amount_cents) AS amount_cents
    FROM GAMERDATA.RAW.PAYMENTS
    GROUP BY purchase_id, payment_method
),
pivot_methods AS (
    SELECT
        purchase_id,
        LOWER(payment_method) AS payment_method,
        amount_cents
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
    UNPIVOT (
        amount_cents FOR payment_method IN (
            paypal_amount_cents AS paypal,
            credit_card_amount_cents AS credit_card,
            debit_card_amount_cents AS debit_card,
            gift_card_amount_cents AS gift_card,
            digital_wallet_amount_cents AS digital_wallet
        )
    )
)
SELECT
    COUNT(*) AS evaluated_combinations,
    SUM(IFF(
        COALESCE(s.amount_cents, 0)
            <> COALESCE(p.amount_cents, 0),
        1, 0
    )) AS mismatched_combinations,
    SUM(ABS(
        COALESCE(s.amount_cents, 0)
        - COALESCE(p.amount_cents, 0)
    )) AS absolute_reconciliation_difference
FROM source_methods s
FULL OUTER JOIN pivot_methods p
    ON s.purchase_id = p.purchase_id
    AND s.payment_method = p.payment_method;

-- Payment method financial distribution
WITH source_totals AS (
    SELECT
        payment_method,
        COUNT(*) AS payment_records,
        SUM(amount_cents) AS source_amount_cents
    FROM GAMERDATA.RAW.PAYMENTS
    GROUP BY payment_method
),
pivot_totals AS (
    SELECT
        'paypal' AS payment_method,
        SUM(paypal_amount_cents) AS pivot_amount_cents
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT

    UNION ALL

    SELECT
        'credit_card',
        SUM(credit_card_amount_cents)
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT

    UNION ALL

    SELECT
        'debit_card',
        SUM(debit_card_amount_cents)
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT

    UNION ALL

    SELECT
        'gift_card',
        SUM(gift_card_amount_cents)
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT

    UNION ALL

    SELECT
        'digital_wallet',
        SUM(digital_wallet_amount_cents)
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
)
SELECT
    s.payment_method,
    s.payment_records,
    s.source_amount_cents,
    p.pivot_amount_cents,
    s.source_amount_cents - p.pivot_amount_cents
        AS reconciliation_difference,
    ROUND(p.pivot_amount_cents / 100, 2)
        AS payment_amount_dollars,
    ROUND(
        p.pivot_amount_cents * 100.0
        / SUM(p.pivot_amount_cents) OVER (),
        2
    ) AS revenue_percentage
FROM source_totals s
JOIN pivot_totals p
    ON s.payment_method = p.payment_method
ORDER BY s.payment_records DESC;

-- Final development view inventory
SELECT
    table_name,
    table_type
FROM GAMERDATA.INFORMATION_SCHEMA.TABLES
WHERE table_schema = 'DBT_DEV'
ORDER BY table_name;

-- Final model record count reconciliation
WITH model_counts AS (
    SELECT
        'JINJA_CONDITIONALS' AS model_name,
        5000 AS expected_records,
        COUNT(*) AS actual_records
    FROM GAMERDATA.DBT_DEV.JINJA_CONDITIONALS

    UNION ALL

    SELECT 'JINJA_EXPRESSIONS', 1000, COUNT(*)
    FROM GAMERDATA.DBT_DEV.JINJA_EXPRESSIONS

    UNION ALL

    SELECT 'JINJA_LOOPS', 4, COUNT(*)
    FROM GAMERDATA.DBT_DEV.JINJA_LOOPS

    UNION ALL

    SELECT 'JINJA_VARIABLES', 5000, COUNT(*)
    FROM GAMERDATA.DBT_DEV.JINJA_VARIABLES

    UNION ALL

    SELECT 'JINJA_WHITESPACE', 4, COUNT(*)
    FROM GAMERDATA.DBT_DEV.JINJA_WHITESPACE

    UNION ALL

    SELECT 'PAYMENT_METHOD_PIVOT', 5000, COUNT(*)
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
)
SELECT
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
ORDER BY model_name;

-- Final cross-model financial reconciliation
WITH financial_totals AS (
    SELECT
        'RAW_PURCHASES' AS relation_name,
        COUNT(*) AS record_count,
        SUM(purchase_amount_cents) AS total_amount_cents
    FROM GAMERDATA.RAW.PURCHASES

    UNION ALL

    SELECT
        'RAW_PAYMENTS',
        COUNT(*),
        SUM(amount_cents)
    FROM GAMERDATA.RAW.PAYMENTS

    UNION ALL

    SELECT
        'JINJA_CONDITIONALS',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.DBT_DEV.JINJA_CONDITIONALS

    UNION ALL

    SELECT
        'JINJA_VARIABLES',
        COUNT(*),
        SUM(purchase_amount_cents)
    FROM GAMERDATA.DBT_DEV.JINJA_VARIABLES

    UNION ALL

    SELECT
        'PAYMENT_METHOD_PIVOT',
        COUNT(*),
        SUM(total_amount_cents)
    FROM GAMERDATA.DBT_DEV.PAYMENT_METHOD_PIVOT
)
SELECT
    relation_name,
    record_count,
    total_amount_cents,
    ROUND(total_amount_cents / 100, 2) AS total_amount_dollars,
    total_amount_cents - MAX(
        IFF(
            relation_name = 'RAW_PURCHASES',
            total_amount_cents,
            NULL
        )
    ) OVER () AS reconciliation_difference
FROM financial_totals
ORDER BY relation_name;