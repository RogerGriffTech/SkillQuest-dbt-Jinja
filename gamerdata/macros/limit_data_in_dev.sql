{# Restrict development data to a configurable recent date window #}

{% macro limit_data_in_dev(column, days=3) -%}

    {% if target.name == 'dev' -%}
        AND {{ column }} BETWEEN
            DATEADD(day, {{ 1 - days }}, CURRENT_DATE())
            AND CURRENT_DATE()
    {%- endif %}

{%- endmacro %}