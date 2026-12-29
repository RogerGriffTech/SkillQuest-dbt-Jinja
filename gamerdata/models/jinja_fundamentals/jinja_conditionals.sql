
{# Demonstrate Jinja conditional control flow for purchase reporting #}

{{ config(materialized='view') }}

{% set report_mode = 'all' %}
{% set high_value_threshold = 5000 %}

SELECT
    purchase_id,
    player_id,
    product_name,
    product_type,
    purchase_date,
    purchase_amount_cents,
    ROUND(purchase_amount_cents / 100, 2)
        AS purchase_amount_dollars,
    '{{ report_mode }}' AS report_mode

FROM {{ source('raw', 'purchases') }}

{% if report_mode == 'high_value' %}
WHERE purchase_amount_cents >= {{ high_value_threshold }}

{% elif report_mode == 'standard' %}
WHERE purchase_amount_cents < {{ high_value_threshold }}

{% else %}
WHERE 1 = 1

{% endif %}
