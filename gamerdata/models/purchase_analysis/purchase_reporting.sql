{# Generate purchase reports using a configurable reporting start date #}

{{ config(materialized='view') }}

{% set start_date = var('start_date', '2026-01-01') %}

SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    {{ cents_to_dollars('purchase_amount_cents') }}
        AS purchase_amount_dollars,

    CAST('{{ start_date }}' AS DATE)
        AS reporting_start_date

FROM {{ source('raw', 'purchases') }}

WHERE purchase_date >= CAST('{{ start_date }}' AS DATE)