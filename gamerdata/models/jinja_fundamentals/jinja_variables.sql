
{# Demonstrate reusable Jinja variables and derived expressions #}

{{ config(materialized='view') }}

{% set marketplace = 'GamerData' %}
{% set cents_per_dollar = 100 %}
{% set fee_rate = 0.05 %}
{% set high_value_threshold = 5000 %}
{% set threshold_dollars = high_value_threshold / cents_per_dollar %}

SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,

    '{{ marketplace }}' AS marketplace_name,

    ROUND(
        purchase_amount_cents / {{ cents_per_dollar }},
        2
    ) AS purchase_amount_dollars,

    {{ fee_rate }} AS transaction_fee_rate,

    ROUND(
        purchase_amount_cents / {{ cents_per_dollar }}
        * {{ fee_rate }},
        2
    ) AS estimated_transaction_fee,

    {{ threshold_dollars }} AS high_value_threshold_dollars,

    CASE
        WHEN purchase_amount_cents >= {{ high_value_threshold }}
            THEN 'HIGH_VALUE'
        ELSE 'STANDARD'
    END AS purchase_classification

FROM {{ source('raw', 'purchases') }}
