{# Generate purchase-level payment method columns dynamically #}

{{ config(materialized='view') }}

{% set payment_methods = [
    'paypal',
    'credit_card',
    'debit_card',
    'gift_card',
    'digital_wallet'
] %}

SELECT
    purchase_id,
    COUNT(*) AS payment_count,
    SUM(amount_cents) AS total_amount_cents,

    {% for method in payment_methods -%}
    SUM(
        CASE
            WHEN payment_method = '{{ method }}'
                THEN amount_cents
            ELSE 0
        END
    ) AS {{ method }}_amount_cents{% if not loop.last %},{% endif %}
    {% endfor -%}

FROM {{ source('raw', 'payments') }}

GROUP BY purchase_id