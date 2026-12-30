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