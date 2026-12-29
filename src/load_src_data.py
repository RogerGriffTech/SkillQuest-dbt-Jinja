
import os
from pathlib import Path

import snowflake.connector
import yaml


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = PROJECT_ROOT / "data"

PROFILES_PATH = Path.home() / ".dbt" / "profiles.yml"

PROFILE_NAME = "gamerdata"
TARGET_NAME = "dev"

SOURCE_SCHEMA = "RAW"

DATASETS = {
    "PLAYERS": {
        "filename": "players.csv",
        "expected_rows": 1000
    },
    "PURCHASES": {
        "filename": "purchases.csv",
        "expected_rows": 5000
    },
    "PAYMENTS": {
        "filename": "payments.csv",
        "expected_rows": 6500
    }
}


def get_connection_config():
    with PROFILES_PATH.open(
        mode="r",
        encoding="utf-8"
    ) as profile_file:
        profiles = yaml.safe_load(profile_file)

    profile = profiles[PROFILE_NAME]["outputs"][TARGET_NAME]

    password = os.environ.get(
        "DBT_ENV_SECRET_SNOWFLAKE_PASSWORD"
    )

    if not password:
        raise RuntimeError(
            "DBT_ENV_SECRET_SNOWFLAKE_PASSWORD is not set."
        )

    return {
        "account": profile["account"],
        "user": profile["user"],
        "password": password,
        "authenticator": profile.get(
            "authenticator",
            "username_password_mfa"
        ),
        "role": profile["role"],
        "warehouse": profile["warehouse"],
        "database": profile["database"],
        "schema": SOURCE_SCHEMA
    }


def validate_local_files():
    for dataset in DATASETS.values():
        file_path = DATA_DIR / dataset["filename"]

        if not file_path.is_file():
            raise FileNotFoundError(
                f"Source file not found: {file_path}"
            )


def validate_empty_tables(cursor):
    nonempty_tables = []

    for table_name in DATASETS:
        cursor.execute(
            f"SELECT COUNT(*) FROM {table_name}"
        )

        record_count = cursor.fetchone()[0]

        if record_count != 0:
            nonempty_tables.append(
                f"{table_name}: {record_count:,} records"
            )

    if nonempty_tables:
        raise RuntimeError(
            "Ingestion stopped because RAW tables "
            "are not empty: "
            + ", ".join(nonempty_tables)
        )


def load_table(cursor, table_name, dataset):
    file_path = (
        DATA_DIR / dataset["filename"]
    ).resolve()

    file_uri = f"file://{file_path.as_posix()}"

    print()
    print(f"Loading {table_name}")
    print("-" * 50)

    put_sql = f"""
        PUT '{file_uri}'
        @%{table_name}
        AUTO_COMPRESS = TRUE
        OVERWRITE = TRUE
    """

    cursor.execute(put_sql)

    put_columns = [
        column[0].lower()
        for column in cursor.description
    ]

    put_results = [
        dict(zip(put_columns, row))
        for row in cursor.fetchall()
    ]

    for result in put_results:
        print(
            f"Uploaded file: {result['target']}"
        )
        print(
            f"Upload status: {result['status']}"
        )

        if result["status"] not in {
            "UPLOADED", "SKIPPED"
        }:
            raise RuntimeError(
                f"File upload failed: {result}"
            )

    copy_sql = f"""
        COPY INTO {table_name}
        FROM @%{table_name}
        FILES = ('{dataset["filename"]}.gz')
        FILE_FORMAT = (
            TYPE = CSV
            SKIP_HEADER = 1
            FIELD_OPTIONALLY_ENCLOSED_BY = '"'
            DATE_FORMAT = 'YYYY-MM-DD'
            ERROR_ON_COLUMN_COUNT_MISMATCH = TRUE
        )
        ON_ERROR = 'ABORT_STATEMENT'
        PURGE = TRUE
    """

    cursor.execute(copy_sql)

    copy_columns = [
        column[0].lower()
        for column in cursor.description
    ]

    copy_results = [
        dict(zip(copy_columns, row))
        for row in cursor.fetchall()
    ]

    rows_parsed = 0
    rows_loaded = 0
    errors_seen = 0

    for result in copy_results:
        print(f"Load status: {result['status']}")

        rows_parsed += result["rows_parsed"]
        rows_loaded += result["rows_loaded"]
        errors_seen += result["errors_seen"]

    print(f"Rows parsed: {rows_parsed:,}")
    print(f"Rows loaded: {rows_loaded:,}")
    print(f"Errors seen: {errors_seen:,}")

    if (
        rows_loaded != dataset["expected_rows"]
        or errors_seen != 0
    ):
        raise RuntimeError(
            f"Unexpected load results for {table_name}."
        )

    cursor.execute(
        f"SELECT COUNT(*) FROM {table_name}"
    )

    actual_count = cursor.fetchone()[0]

    print(f"Table record count: {actual_count:,}")

    if actual_count != dataset["expected_rows"]:
        raise RuntimeError(
            f"Record count mismatch for {table_name}."
        )

    print(f"[PASS] {table_name} loaded successfully.")

    return rows_loaded


def main():
    print("GamerData Snowflake source ingestion")
    print("=" * 50)

    validate_local_files()

    connection_config = get_connection_config()

    with snowflake.connector.connect(
        **connection_config
    ) as connection:

        with connection.cursor() as cursor:

            cursor.execute("""
                SELECT
                    CURRENT_ROLE(),
                    CURRENT_WAREHOUSE(),
                    CURRENT_DATABASE(),
                    CURRENT_SCHEMA()
            """)

            role, warehouse, database, schema = (
                cursor.fetchone()
            )

            print(f"Role: {role}")
            print(f"Warehouse: {warehouse}")
            print(f"Database: {database}")
            print(f"Schema: {schema}")

            validate_empty_tables(cursor)

            print()
            print("[PASS] All RAW tables are empty.")

            total_loaded = 0

            for table_name, dataset in DATASETS.items():
                total_loaded += load_table(
                    cursor,
                    table_name,
                    dataset
                )

    print()
    print("=" * 50)
    print(f"Total records loaded: {total_loaded:,}")
    print("Source data ingestion completed successfully.")


if __name__ == "__main__":
    main()
