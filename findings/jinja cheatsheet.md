# Jinja cheatsheet

GamerData — dbt with Snowflake. Use these examples to write reusable SQL and inspect the resulting SQL before executing a model.

## Core delimiters

| Syntax | Meaning |
|---|---|
| `{{ expression }}` | Evaluate an expression and insert the result |
| `{% statement %}` | Execute template logic such as set, if or for |
| `{# comment #}` | Jinja comment, removed from compiled SQL |
| `{%- ... -%}` | Trim whitespace before and after a statement |
| `{{- ... -}}` | Trim whitespace around an expression |
| `{#- ... -#}` | Trim whitespace around a comment |

### Expressions, statements and comments

Jinja renders text before Snowflake evaluates SQL. Quote generated string values for SQL; do not quote numeric expressions unless you need strings.

**Source — excerpt from jinja_expressions.sql**

```sql
{# Marketplace metadata #}
{% set marketplace = 'GamerData' %}
SELECT
    '{{ marketplace }}' AS marketplace_name,
    {{ 10 * 5 }} AS example_calculation
```

**Compiled fragment (verified expressions)**

```sql
SELECT
    'GamerData' AS marketplace_name,
    50 AS example_calculation
```

## Local variables: set

Define a value once and reuse it in multiple expressions. Local variables are Jinja values, not SQL columns.

**Source — excerpts from jinja_variables.sql**

```sql
{% set cents_per_dollar = 100 %}
{% set fee_rate = 0.05 %}
{% set high_value_threshold = 5000 %}
{% set threshold_dollars = high_value_threshold / cents_per_dollar %}

SELECT
    ROUND(
        purchase_amount_cents / {{ cents_per_dollar }},
        2
    ) AS purchase_amount_dollars,
    {{ fee_rate }} AS transaction_fee_rate,
    {{ threshold_dollars }} AS high_value_threshold_dollars
FROM {{ source('raw', 'purchases') }}
```

**Compiled equivalent (selected validated columns)**

```sql
SELECT
    ROUND(
        purchase_amount_cents / 100,
        2
    ) AS purchase_amount_dollars,
    0.05 AS transaction_fee_rate,
    50.0 AS high_value_threshold_dollars
FROM GAMERDATA.RAW.PURCHASES
```

## Conditional generation: if / elif / else

Only the matched branch emits SQL. An SQL CASE, in contrast, evaluates against rows in the warehouse.

**Source — conditional section of jinja_conditionals.sql**

```sql
{% if report_mode == 'high_value' %}
WHERE purchase_amount_cents >= {{ high_value_threshold }}

{% elif report_mode == 'standard' %}
WHERE purchase_amount_cents < {{ high_value_threshold }}

{% else %}
WHERE 1 = 1

{% endif %}
```

| Local report_mode | Verified compiled SQL fragment | Result |
|---|---|---:|
| high_value | `WHERE purchase_amount_cents >= 5000` | 839 |
| standard | `WHERE purchase_amount_cents < 5000` | 4,161 |
| all | `WHERE 1 = 1` | 5,000 |

Set report_mode and high_value_threshold before the SELECT. In this example the threshold is 5000 cents. ELSE is a fallback for every unmatched value, not only all.

## Loops: for, loop.index, loop.last

A list can produce repetitive SQL; loop.index is 1-based. loop.last lets you suppress a separator in the last iteration.

**Source — jinja_loops.sql**

```sql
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
```

**Compiled SQL — verified query**

```sql
SELECT
    1 AS product_category_id,
    'game' AS product_type


UNION ALL




SELECT
    2 AS product_category_id,
    'dlc' AS product_type


UNION ALL




SELECT
    3 AS product_category_id,
    'in_game_item' AS product_type


UNION ALL




SELECT
    4 AS product_category_id,
    'subscription' AS product_type
```

| Loop property | Meaning |
|---|---|
| loop.index | 1-based position |
| loop.index0 | 0-based position |
| loop.first | True on first iteration |
| loop.last | True on final iteration |
| loop.length | Number of iterations |
| loop.revindex | Remaining position, counting down to 1 |

When generating a SELECT list, use a comma only when another item follows.

**Illustrative extension — not yet implemented or validated in this project**

```sql
{% set methods = ['paypal', 'credit_card', 'debit_card'] %}
SELECT
    {% for method in methods %}
    SUM(CASE WHEN payment_method = '{{ method }}'
             THEN amount_cents ELSE 0 END) AS {{ method }}_cents{% if not loop.last %},{% endif %}
    {% endfor %}
FROM {{ source('raw', 'payments') }}
```

**Expected generated SQL (illustrative)**

```sql
SELECT
    SUM(CASE WHEN payment_method = 'paypal'
             THEN amount_cents ELSE 0 END) AS paypal_cents,
    SUM(CASE WHEN payment_method = 'credit_card'
             THEN amount_cents ELSE 0 END) AS credit_card_cents,
    SUM(CASE WHEN payment_method = 'debit_card'
             THEN amount_cents ELSE 0 END) AS debit_card_cents
FROM GAMERDATA.RAW.PAYMENTS
```

## Whitespace control

A minus immediately after an opening delimiter removes whitespace on its left; a minus immediately before a closing delimiter removes whitespace on its right. Use selectively so SQL tokens remain separated.

**Source — jinja_whitespace.sql**

```sql
{# Demonstrate Jinja whitespace control while preserving generated SQL logic #}

{{ config(materialized='view') }}

{%- set product_types = [
    'game',
    'dlc',
    'in_game_item',
    'subscription'
] -%}

{% for product_type in product_types -%}
SELECT
    {{ loop.index }} AS product_category_id,
    '{{ product_type }}' AS product_type
{% if not loop.last -%}
UNION ALL
{% endif -%}
{% endfor -%}
```

**Compiled SQL — verified query**

```sql
SELECT
    1 AS product_category_id,
    'game' AS product_type
UNION ALL
SELECT
    2 AS product_category_id,
    'dlc' AS product_type
UNION ALL
SELECT
    3 AS product_category_id,
    'in_game_item' AS product_type
UNION ALL
SELECT
    4 AS product_category_id,
    'subscription' AS product_type
```

Actual comparison: 44 to 17 total lines, 29 to 2 blank lines, 374 to 320 reported characters. Normalized SQL identical (268 characters each); both views returned identical four rows. Formatting is not a performance optimization.

## Useful dbt-specific Jinja

| Construct | Purpose |
|---|---|
| `{{ config(materialized='view') }}` | Configure a model as an ordinary SQL view |
| `{{ source('raw', 'purchases') }}` | Resolve a declared source relation and record its dependency |
| `{{ ref('model_name') }}` | Resolve another dbt model and record its dependency |
| `{{ var('start_date', '2026-01-01') }}` | Read a dbt project/CLI variable with a default |
| `target.name` | Inspect the active target, e.g. dev or prod |
| `{% macro name(argument) %} ... {% endmacro %}` | Define reusable template logic |

The ref, var, target and macro examples are reference syntax; the new macro and override exercises are reserved for later project steps.

## Parse, compile and run

- Parsing discovers resources and dependencies; execute is false.
- Once the execution-capable compilation phase begins, execute is true. Jinja generates SQL; run_query may issue a database query and return results.
- dbt run sends model SQL to the warehouse. Snowflake evaluates SQL, not Jinja. For ordinary views the SELECT is evaluated when queried.
- Guard result access in run_query with if execute. Do not assume a compile is always warehouse-free.

**Illustrative run_query guard (not executed in Step 4)**

```sql
{% if execute %}
    {% set results = run_query('select count(*) from GAMERDATA.RAW.PLAYERS') %}
    {% set player_count = results.columns[0].values()[0] %}
{% else %}
    {% set player_count = 0 %}
{% endif %}
SELECT {{ player_count }} AS player_count
```

With access to the validated source, execution-capable rendering would emit SELECT 1000 AS player_count. This is an illustrative query-dependent literal, not a validated model in this section.

## Debugging checklist

1. Compile the specific model: `dbt compile --select jinja_variables --target dev`.
2. Open its file in target/compiled/gamerdata/models/jinja_fundamentals/.
3. Check table references, quotes, literals, selected conditions, separators and unresolved delimiters.
4. Run the model: `dbt run --select jinja_variables --target dev`.
5. Query the resulting view and compare counts, keys and financial totals to the source.

Common mistakes: unclosed blocks, SQL string literals missing quotes, passing a column name as a string when an identifier is needed, a trailing comma or UNION ALL, confusing local set variables with dbt var(), and trimming whitespace until SQL tokens run together.

See [03_jinja_syntax_fundamentals.md](03_jinja_syntax_fundamentals.md) for complete models, all three actual conditional outputs and the validation evidence. Snippets above are shortened or illustrative where indicated.
