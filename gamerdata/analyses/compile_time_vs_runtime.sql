{% set purchases_relation = source('raw', 'purchases') %}

{% set count_query %}
    SELECT COUNT(*)
    FROM {{ purchases_relation }}
{% endset %}

{% if execute %}
    {% set results = run_query(count_query) %}
    {% set compile_time_count = results.columns[0].values()[0] | int %}
{% else %}
    {% set compile_time_count = 0 %}
{% endif %}

WITH runtime_counts AS (
    SELECT COUNT(*) AS runtime_purchase_count
    FROM {{ purchases_relation }}
)

SELECT
    {{ compile_time_count }} AS compile_time_purchase_count,
    runtime_purchase_count,
    {{ compile_time_count }} - runtime_purchase_count AS count_difference
FROM runtime_counts