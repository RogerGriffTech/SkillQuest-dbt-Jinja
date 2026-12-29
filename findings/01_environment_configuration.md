# 01 — Environment Configuration

## Objective
Establish a reproducible dbt/Snowflake environment for GamerData, with separate development and production targets for target-dependent Jinja compilation.

## Environment

| Component | Version or configuration |
|---|---|
| OS | Windows 11 |
| Python | 3.13.14 |
| dbt Core | 1.12.8 |
| dbt Snowflake | 1.12.6 |
| Jinja2 | 3.1.6 |
| Snowflake connector | 5.4.0 |
| Project and profile | gamerdata |
| Repository | SkillQuest-dbt-Jinja |

![Environment architecture](images/environment_architecture.png)

## Project initialization

A local virtual environment was created and dependencies installed. The project was initialized using `dbt init gamerdata --skip-profile-setup`; generated example models were removed. The existing README and ignore rules were retained. Default model materialization is view.

### Final local repository structure

The dbt project was moved into `gamerdata/` to keep native dbt resources separate from supporting Snowflake scripts, independent validations and findings.

```text
dbt jinja/
├── .venv/
├── gamerdata/
│   ├── analyses/
│   ├── macros/
│   ├── models/
│   ├── seeds/
│   ├── snapshots/
│   ├── tests/
│   ├── target/ (generated)
│   └── dbt_project.yml
├── snowflake/
│   └── environment_setup.sql
├── validations/ (reserved for later independent checks)
├── findings/
│   ├── 01_environment_configuration.md
│   └── images/
│       └── environment_architecture.png
├── .gitignore
├── README.md
└── requirements.txt
```

Run dbt commands from `gamerdata/` with the root virtual environment active. Generated logs, target artifacts and credentials remain excluded from version control. Empty directories may not appear in Git until populated.

### Snowsight workspace

```text
My Workspace/
└── GamerData/
    ├── environment_setup.sql
    └── scratch.sql
```

Environment setup and ad hoc validation queries are organized separately in Snowsight. These workspace files are not automatically synchronized to the local repository. A sanitized local copy of `environment_setup.sql` preserves provisioning, role assignment (with a username placeholder), and related validation queries. Temporary scratch queries are not committed. Environment validations remain in the provisioning script to avoid duplication; `validations/` is reserved for independent data and transformation checks.

## Snowflake configuration

| Resource | Actual configuration |
|---|---|
| Database | GAMERDATA |
| Warehouse | GAMERDATA_WH |
| Warehouse type | ADAPTIVE |
| State | ENABLED |
| Maximum query performance level | Small |
| Query throughput multiplier | 9 |
| Auto-resume | true |
| Owner | SYSADMIN |
| Role | GAMERDATA_ROLE |
| Source schema | RAW |
| Development schema | DBT_DEV |
| Production schema | DBT_PROD |

The actual warehouse is Adaptive rather than the proposed standard X-Small. Traditional size and auto-suspend fields were blank. Compute cost may differ from the initial assumption. The same role and warehouse are used for both targets for this learning exercise, not as a production security isolation pattern. Current role grants and active execution context were validated; future SELECT grants were subsequently verified after restructuring. The original warehouse creation SQL is preserved as executed; it does not guarantee the same warehouse type on another account.

## dbt connection targets

| Property | dev | prod |
|---|---|---|
| Database | GAMERDATA | GAMERDATA |
| Schema | DBT_DEV | DBT_PROD |
| Warehouse | GAMERDATA_WH | GAMERDATA_WH |
| Role | GAMERDATA_ROLE | GAMERDATA_ROLE |
| Threads | 4 | 4 |
| Default | Yes | No |

Authentication uses `username_password_mfa` and the password expression `{{ env_var('DBT_ENV_SECRET_SNOWFLAKE_PASSWORD') }}`. The password was supplied through a session-scoped PowerShell environment variable. The initial availability check returned False; after setting the variable it returned True. Credentials and local profiles are excluded from the repository.

## Validation results

| Validation | Observed result | Status |
|---|---|---|
| Database, warehouse, schemas, current grants and context | Confirmed | Passed |
| Password environment variable | True | Passed |
| `dbt debug --target dev` | 19:38:31 All checks passed! | Passed |
| `dbt debug --target prod` | 19:40:15 All checks passed! | Passed |
| `dbt parse --no-partial-parse` | Parsed; performance info generated | Passed |
| `dbt ls` | 568 macros; no nodes selected | Passed |
| `Test-Path .\target\manifest.json` | True | Passed |

### Post-restructuring validation

| Validation | Observed result | Status |
|---|---|---|
| Development connectivity | All checks passed! | Passed |
| Production connectivity | All checks passed! | Passed |
| Full project parsing | 20:01:49; performance info generated under `gamerdata/target/` | Passed |
| Nested manifest | True | Passed |
| Future source table grants | SELECT on future RAW tables to GAMERDATA_ROLE; grant option false | Passed |

### Expected warnings

`models.gamerdata` is an unused configuration path because no project models exist yet. `No nodes selected!` is expected for the empty project. The discovered macros are framework/adapter resources, not evidence of assignment macro implementation.

## Findings and next steps

The environment is ready for source data generation. Both targets connect successfully, enabling later comparison of development and production compiled SQL. No source tables or assignment models have been created or executed yet. Assignment rubric deliverables remain to be implemented.
