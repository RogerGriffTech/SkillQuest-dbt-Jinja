{# Demonstrate Jinja expressions, statements and comments #}

{{ config(materialized='view') }}

{% set marketplace = 'GamerData' %}

SELECT
    player_id,
    username,
    country,
    account_type,
    signup_date,
    '{{ marketplace }}' AS marketplace_name,
    {{ 10 * 5 }} AS example_calculation
FROM {{ source('raw', 'players') }}
