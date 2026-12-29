USE ROLE GAMERDATA_ROLE;
USE WAREHOUSE GAMERDATA_WH;
USE DATABASE GAMERDATA;
USE SCHEMA RAW;


CREATE TABLE IF NOT EXISTS PLAYERS (
    player_id VARCHAR(10) NOT NULL,
    username VARCHAR(100) NOT NULL,
    country VARCHAR(50) NOT NULL,
    account_type VARCHAR(20) NOT NULL,
    signup_date DATE NOT NULL,

    CONSTRAINT pk_players
        PRIMARY KEY (player_id)
);


CREATE TABLE IF NOT EXISTS PURCHASES (
    purchase_id VARCHAR(10) NOT NULL,
    player_id VARCHAR(10) NOT NULL,
    product_name VARCHAR(150) NOT NULL,
    product_type VARCHAR(30) NOT NULL,
    purchase_date DATE NOT NULL,
    purchase_amount_cents NUMBER(12, 0) NOT NULL,

    CONSTRAINT pk_purchases
        PRIMARY KEY (purchase_id),

    CONSTRAINT fk_purchases_players
        FOREIGN KEY (player_id)
        REFERENCES PLAYERS (player_id)
);


CREATE TABLE IF NOT EXISTS PAYMENTS (
    payment_id VARCHAR(10) NOT NULL,
    purchase_id VARCHAR(10) NOT NULL,
    payment_method VARCHAR(30) NOT NULL,
    amount_cents NUMBER(12, 0) NOT NULL,
    payment_date DATE NOT NULL,
    payment_status VARCHAR(20) NOT NULL,

    CONSTRAINT pk_payments
        PRIMARY KEY (payment_id),

    CONSTRAINT fk_payments_purchases
        FOREIGN KEY (purchase_id)
        REFERENCES PURCHASES (purchase_id)
);

-- VALIDATIONS
SHOW TABLES IN SCHEMA GAMERDATA.RAW;

SELECT
    table_name,
    ordinal_position,
    column_name,
    data_type,
    character_maximum_length,
    numeric_precision,
    numeric_scale,
    is_nullable
FROM GAMERDATA.INFORMATION_SCHEMA.COLUMNS
WHERE table_schema = 'RAW'
    AND table_name IN (
        'PLAYERS',
        'PURCHASES',
        'PAYMENTS'
    )
ORDER BY
    table_name,
    ordinal_position;

SHOW PRIMARY KEYS IN SCHEMA GAMERDATA.RAW;

SHOW IMPORTED KEYS IN SCHEMA GAMERDATA.RAW;

SELECT
    'PLAYERS' AS table_name,
    COUNT(*) AS record_count
FROM GAMERDATA.RAW.PLAYERS

UNION ALL

SELECT
    'PURCHASES',
    COUNT(*)
FROM GAMERDATA.RAW.PURCHASES

UNION ALL

SELECT
    'PAYMENTS',
    COUNT(*)
FROM GAMERDATA.RAW.PAYMENTS;