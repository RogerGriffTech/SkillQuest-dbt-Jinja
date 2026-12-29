# Jinja in dbt: syntax, control flow, variables and macros

## Learning objective

Write and debug the Jinja that makes dbt models reusable, and always check what it compiles to.

## Expected findings

1. A cheat sheet with your own examples of `{{ }}`, `{% %}` and `{# #}`; `{% set %}`; `{% if %}`/`{% elif %}`/`{% else %}`; `{% for %}` with `loop.last` and `loop.index`; whitespace control with `{%- -%}`.
2. A model that pivots payment methods into columns with a `{% for %}` loop over a list set at the top of the model, with no trailing comma.
3. Two macros in `macros/`: `cents_to_dollars(column, scale=2)`, and `limit_data_in_dev(column, days=3)` that adds a date filter only when `target.name` is `'dev'`. Use both in models.
4. A model that reads a project variable with `var('start_date', '2026-01-01')` and is run once with `--vars` to override it.
5. For each item above, the compiled SQL from `target/compiled` next to the Jinja source.
6. A note on when Jinja runs (compile time) versus when SQL runs, and what `execute` and `run_query` are for.

## Grading rubric · up to 30 XP

| Criteria | XP |
|---|---:|
| Correct syntax and control flow | 6 |
| Working loop without the trailing-comma bug | 5 |
| Macros with arguments and defaults, used in models | 8 |
| Compiled SQL reviewed and compile time versus run time explained | 6 |
| Clear, well-organised write-up | 5 |
| **Total** | **30** |

## Business Scenario

### GamerData — Digital Gaming Marketplace

GamerData operates an online gaming marketplace where players purchase video games, downloadable content (DLC), in-game items and subscriptions.

As the marketplace expands, its data engineering team faces duplicated SQL logic, manual changes to payment-method reporting and unnecessary historical data processing during development. The team aims to use Jinja to create reusable, configurable and maintainable transformations while reviewing generated SQL before execution.

### Data sources

| Dataset | Records | Grain |
|---|---:|---|
| Players | 1,000 | One record per player |
| Purchases | 5,000 | One record per purchase |
| Payments | 6,500 | One record per payment transaction |

The synthetic datasets support credit card, debit card, PayPal, gift card and digital wallet payments, including split payments. Monetary amounts are stored as integer cents at the source.

### Business use cases and expected outcomes

- Dynamically generate payment-method reporting columns without manually rewriting aggregation logic.
- Standardize monetary conversions from cents to dollars through reusable macros.
- Restrict development processing to recent transactions to reduce unnecessary compute consumption.
- Support configurable reporting start dates without modifying model source code.
- Improve maintainability by reducing duplicated SQL and using environment-specific logic.
- Review compiled SQL to identify templating errors before execution.
