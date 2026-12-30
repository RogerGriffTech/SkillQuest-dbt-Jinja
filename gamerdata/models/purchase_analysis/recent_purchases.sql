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