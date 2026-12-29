USE ROLE GAMERDATA_ROLE;
USE WAREHOUSE GAMERDATA_WH;
USE DATABASE GAMERDATA;
USE SCHEMA RAW;

SELECT
    'PLAYERS' AS table_name,
    COUNT(*) AS record_count
FROM PLAYERS

UNION ALL

SELECT
    'PURCHASES',
    COUNT(*)
FROM PURCHASES

UNION ALL

SELECT
    'PAYMENTS',
    COUNT(*)
FROM PAYMENTS;

SELECT
    'PLAYERS' AS table_name,
    COUNT(*) AS total_records,
    COUNT(DISTINCT player_id) AS unique_ids,
    COUNT(*) - COUNT(DISTINCT player_id) AS duplicate_ids
FROM PLAYERS

UNION ALL

SELECT
    'PURCHASES',
    COUNT(*),
    COUNT(DISTINCT purchase_id),
    COUNT(*) - COUNT(DISTINCT purchase_id)
FROM PURCHASES

UNION ALL

SELECT
    'PAYMENTS',
    COUNT(*),
    COUNT(DISTINCT payment_id),
    COUNT(*) - COUNT(DISTINCT payment_id)
FROM PAYMENTS;

SELECT
    'PLAYERS' AS table_name,
    COUNT(*) AS invalid_records
FROM PLAYERS
WHERE player_id IS NULL
    OR TRIM(player_id) = ''
    OR username IS NULL
    OR TRIM(username) = ''
    OR country IS NULL
    OR TRIM(country) = ''
    OR account_type IS NULL
    OR TRIM(account_type) = ''
    OR signup_date IS NULL

UNION ALL

SELECT
    'PURCHASES',
    COUNT(*)
FROM PURCHASES
WHERE purchase_id IS NULL
    OR TRIM(purchase_id) = ''
    OR player_id IS NULL
    OR TRIM(player_id) = ''
    OR product_name IS NULL
    OR TRIM(product_name) = ''
    OR product_type IS NULL
    OR TRIM(product_type) = ''
    OR purchase_date IS NULL
    OR purchase_amount_cents IS NULL

UNION ALL

SELECT
    'PAYMENTS',
    COUNT(*)
FROM PAYMENTS
WHERE payment_id IS NULL
    OR TRIM(payment_id) = ''
    OR purchase_id IS NULL
    OR TRIM(purchase_id) = ''
    OR payment_method IS NULL
    OR TRIM(payment_method) = ''
    OR amount_cents IS NULL
    OR payment_date IS NULL
    OR payment_status IS NULL
    OR TRIM(payment_status) = '';

SELECT
    'Orphaned purchases' AS validation_name,
    COUNT(*) AS invalid_records
FROM PURCHASES p
LEFT JOIN PLAYERS pl
    ON p.player_id = pl.player_id
WHERE pl.player_id IS NULL

UNION ALL

SELECT
    'Orphaned payments',
    COUNT(*)
FROM PAYMENTS pm
LEFT JOIN PURCHASES p
    ON pm.purchase_id = p.purchase_id
WHERE p.purchase_id IS NULL;

SELECT
    'Invalid account types' AS validation_name,
    COUNT(*) AS invalid_records
FROM PLAYERS
WHERE account_type NOT IN ('FREE', 'PREMIUM')

UNION ALL

SELECT
    'Invalid product types',
    COUNT(*)
FROM PURCHASES
WHERE product_type NOT IN (
    'game',
    'dlc',
    'in_game_item',
    'subscription'
)

UNION ALL

SELECT
    'Invalid payment methods',
    COUNT(*)
FROM PAYMENTS
WHERE payment_method NOT IN (
    'paypal',
    'credit_card',
    'debit_card',
    'gift_card',
    'digital_wallet'
)

UNION ALL

SELECT
    'Non-completed payments',
    COUNT(*)
FROM PAYMENTS
WHERE payment_status <> 'COMPLETED'

UNION ALL

SELECT
    'Non-positive purchase amounts',
    COUNT(*)
FROM PURCHASES
WHERE purchase_amount_cents <= 0

UNION ALL

SELECT
    'Non-positive payment amounts',
    COUNT(*)
FROM PAYMENTS
WHERE amount_cents <= 0;

SELECT
    'Purchases before player signup' AS validation_name,
    COUNT(*) AS invalid_records
FROM PURCHASES p
INNER JOIN PLAYERS pl
    ON p.player_id = pl.player_id
WHERE p.purchase_date < pl.signup_date

UNION ALL

SELECT
    'Payment date discrepancies',
    COUNT(*)
FROM PAYMENTS pm
INNER JOIN PURCHASES p
    ON pm.purchase_id = p.purchase_id
WHERE pm.payment_date <> p.purchase_date

UNION ALL

SELECT
    'Future-dated purchases',
    COUNT(*)
FROM PURCHASES
WHERE purchase_date > DATE '2026-12-29'

UNION ALL

SELECT
    'Future-dated signups',
    COUNT(*)
FROM PLAYERS
WHERE signup_date > DATE '2026-12-29'

UNION ALL

SELECT
    'Future-dated payments',
    COUNT(*)
FROM PAYMENTS
WHERE payment_date > DATE '2026-12-29';

WITH payment_totals AS (
    SELECT
        purchase_id,
        SUM(amount_cents) AS total_payment_cents
    FROM PAYMENTS
    GROUP BY purchase_id
)

SELECT
    COUNT(*) AS total_purchases,
    COUNT_IF(
        pm.purchase_id IS NULL
    ) AS purchases_without_payments,
    COUNT_IF(
        p.purchase_amount_cents
        <> COALESCE(pm.total_payment_cents, 0)
    ) AS amount_discrepancies
FROM PURCHASES p
LEFT JOIN payment_totals pm
    ON p.purchase_id = pm.purchase_id;

WITH payment_summary AS (
    SELECT
        p.purchase_id,
        COUNT(pm.payment_id) AS payment_count,
        COUNT(DISTINCT pm.payment_method) AS distinct_methods
    FROM PURCHASES p
    LEFT JOIN PAYMENTS pm
        ON p.purchase_id = pm.purchase_id
    GROUP BY p.purchase_id
)

SELECT
    COUNT_IF(
        payment_count = 1
    ) AS single_payment_purchases,
    COUNT_IF(
        payment_count = 2
    ) AS split_payment_purchases,
    COUNT_IF(
        payment_count NOT IN (1, 2)
    ) AS invalid_payment_counts,
    COUNT_IF(
        payment_count = 2
        AND distinct_methods <> 2
    ) AS duplicate_split_methods
FROM payment_summary;

WITH purchase_totals AS (
    SELECT
        SUM(purchase_amount_cents) AS total_purchase_cents
    FROM PURCHASES
),

payment_totals AS (
    SELECT
        SUM(amount_cents) AS total_payment_cents
    FROM PAYMENTS
)

SELECT
    p.total_purchase_cents,
    pm.total_payment_cents,
    p.total_purchase_cents
        - pm.total_payment_cents AS difference_cents
FROM purchase_totals p
CROSS JOIN payment_totals pm;

SELECT
    account_type,
    COUNT(*) AS player_count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (),
        2
    ) AS percentage
FROM PLAYERS
GROUP BY account_type
ORDER BY player_count DESC;

SELECT
    country,
    COUNT(*) AS player_count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (),
        2
    ) AS percentage
FROM PLAYERS
GROUP BY country
ORDER BY player_count DESC;

SELECT
    product_type,
    COUNT(*) AS purchase_count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (),
        2
    ) AS percentage
FROM PURCHASES
GROUP BY product_type
ORDER BY purchase_count DESC;

SELECT
    payment_method,
    COUNT(*) AS payment_count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (),
        2
    ) AS percentage
FROM PAYMENTS
GROUP BY payment_method
ORDER BY payment_count DESC;

SELECT
    MIN(purchase_date) AS earliest_purchase_date,
    MAX(purchase_date) AS latest_purchase_date,
    COUNT_IF(
        purchase_date < DATE '2026-01-01'
    ) AS historical_purchases,
    COUNT_IF(
        purchase_date BETWEEN
            DATEADD(DAY, -2, DATE '2026-12-29')
            AND DATE '2026-12-29'
    ) AS recent_purchases
FROM PURCHASES;