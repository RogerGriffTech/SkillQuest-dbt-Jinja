
{# Demonstrate Jinja loops, loop.index and loop.last #}

{{ config(materialized='view') }}

{% set product_types = [
    'game',
    'dlc',
    'in_game_item',
    'subscription'
] %}

{% for product_type in product_types %}

SELECT
    {{ loop.index }} AS product_category_id,
    '{{ product_type }}' AS product_type

{% if not loop.last %}
UNION ALL
{% endif %}

{% endfor %}
