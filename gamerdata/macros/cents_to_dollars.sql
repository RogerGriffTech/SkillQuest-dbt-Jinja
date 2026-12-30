{# Convert integer cents to dollars using configurable rounding precision #}

{% macro cents_to_dollars(column, scale=2) -%}
    ROUND(({{ column }}) / 100.0, {{ scale }})
{%- endmacro %}