USE ROLE GAMERDATA_ROLE;
USE WAREHOUSE GAMERDATA_WH;
USE DATABASE GAMERDATA;
USE SCHEMA RAW;

-- Compile-time versus runtime purchase count reconciliation
WITH runtime_counts AS (
    SELECT COUNT(*) AS runtime_purchase_count
    FROM GAMERDATA.RAW.PURCHASES
)

SELECT
    5000 AS compile_time_purchase_count,
    runtime_purchase_count,
    5000 - runtime_purchase_count AS count_difference
FROM runtime_counts;