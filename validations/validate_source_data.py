
import csv
from collections import Counter, defaultdict
from datetime import date, timedelta
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = PROJECT_ROOT / "data"

REFERENCE_DATE = date(2026, 12, 29)

EXPECTED_COUNTS = {
    "players": 1000,
    "purchases": 5000,
    "payments": 6500
}

VALID_ACCOUNT_TYPES = {"FREE", "PREMIUM"}

VALID_PRODUCT_TYPES = {
    "game",
    "dlc",
    "in_game_item",
    "subscription"
}

VALID_PAYMENT_METHODS = {
    "paypal",
    "credit_card",
    "debit_card",
    "gift_card",
    "digital_wallet"
}

EXPECTED_FIELDS = {
    "players": {
        "player_id", "username", "country",
        "account_type", "signup_date"
    },
    "purchases": {
        "purchase_id", "player_id", "product_name",
        "product_type", "purchase_date",
        "purchase_amount_cents"
    },
    "payments": {
        "payment_id", "purchase_id", "payment_method",
        "amount_cents", "payment_date", "payment_status"
    }
}

validation_results = []


def load_csv(filename):
    with (DATA_DIR / filename).open(
        mode="r",
        encoding="utf-8",
        newline=""
    ) as csv_file:
        reader = csv.DictReader(csv_file)

        dataset = Path(filename).stem

        if set(reader.fieldnames or []) != EXPECTED_FIELDS[dataset]:
            raise ValueError(f"Invalid CSV headers: {filename}")

        return list(reader)


def validate(name, actual, expected):
    passed = actual == expected

    validation_results.append(passed)

    status = "PASS" if passed else "FAIL"

    print(
        f"[{status}] {name}: "
        f"actual={actual}, expected={expected}"
    )


def print_section(title):
    print()
    print("=" * 65)
    print(title)
    print("=" * 65)


def print_distribution(title, values):
    counts = Counter(values)
    total = sum(counts.values())

    print_section(title)

    for value, count in counts.most_common():
        percentage = count / total * 100

        print(
            f"{value:<20} "
            f"{count:>6,} "
            f"({percentage:>6.2f}%)"
        )


def validate_record_counts(datasets):
    print_section("RECORD COUNTS")

    for name, records in datasets.items():
        validate(
            f"{name} record count",
            len(records),
            EXPECTED_COUNTS[name]
        )


def validate_primary_keys(datasets):
    print_section("PRIMARY KEY UNIQUENESS")

    primary_keys = {
        "players": "player_id",
        "purchases": "purchase_id",
        "payments": "payment_id"
    }

    for name, records in datasets.items():
        key = primary_keys[name]

        duplicate_count = (
            len(records)
            - len({row[key] for row in records})
        )

        validate(
            f"{name} duplicate primary keys",
            duplicate_count,
            0
        )


def validate_required_fields(datasets):
    print_section("REQUIRED FIELD COMPLETENESS")

    for name, records in datasets.items():
        invalid_rows = sum(
            any(
                row.get(field) is None
                or not row[field].strip()
                for field in EXPECTED_FIELDS[name]
            )
            for row in records
        )

        validate(
            f"{name} rows with missing values",
            invalid_rows,
            0
        )


def validate_referential_integrity(
    players,
    purchases,
    payments
):
    print_section("REFERENTIAL INTEGRITY")

    player_ids = {
        row["player_id"] for row in players
    }

    purchase_ids = {
        row["purchase_id"] for row in purchases
    }

    orphaned_purchases = sum(
        row["player_id"] not in player_ids
        for row in purchases
    )

    orphaned_payments = sum(
        row["purchase_id"] not in purchase_ids
        for row in payments
    )

    validate(
        "Orphaned purchases",
        orphaned_purchases,
        0
    )

    validate(
        "Orphaned payments",
        orphaned_payments,
        0
    )


def validate_business_rules(
    players,
    purchases,
    payments
):
    print_section("BUSINESS RULES")

    validate(
        "Invalid account types",
        sum(
            row["account_type"] not in VALID_ACCOUNT_TYPES
            for row in players
        ),
        0
    )

    validate(
        "Invalid product types",
        sum(
            row["product_type"] not in VALID_PRODUCT_TYPES
            for row in purchases
        ),
        0
    )

    validate(
        "Invalid payment methods",
        sum(
            row["payment_method"] not in VALID_PAYMENT_METHODS
            for row in payments
        ),
        0
    )

    validate(
        "Non-completed payments",
        sum(
            row["payment_status"] != "COMPLETED"
            for row in payments
        ),
        0
    )

    validate(
        "Non-positive purchase amounts",
        sum(
            int(row["purchase_amount_cents"]) <= 0
            for row in purchases
        ),
        0
    )

    validate(
        "Non-positive payment amounts",
        sum(
            int(row["amount_cents"]) <= 0
            for row in payments
        ),
        0
    )

    account_counts = Counter(
        row["account_type"] for row in players
    )

    validate(
        "FREE accounts",
        account_counts["FREE"],
        800
    )

    validate(
        "PREMIUM accounts",
        account_counts["PREMIUM"],
        200
    )


def validate_chronological_integrity(
    players,
    purchases,
    payments
):
    print_section("CHRONOLOGICAL INTEGRITY")

    signup_dates = {
        row["player_id"]: date.fromisoformat(
            row["signup_date"]
        )
        for row in players
    }

    purchase_dates = {
        row["purchase_id"]: date.fromisoformat(
            row["purchase_date"]
        )
        for row in purchases
    }

    purchases_before_signup = sum(
        date.fromisoformat(row["purchase_date"])
        < signup_dates[row["player_id"]]
        for row in purchases
        if row["player_id"] in signup_dates
    )

    mismatched_payment_dates = sum(
        date.fromisoformat(row["payment_date"])
        != purchase_dates[row["purchase_id"]]
        for row in payments
        if row["purchase_id"] in purchase_dates
    )

    future_purchases = sum(
        purchase_date > REFERENCE_DATE
        for purchase_date in purchase_dates.values()
    )

    future_signups = sum(
        signup_date > REFERENCE_DATE
        for signup_date in signup_dates.values()
    )

    future_payments = sum(
        date.fromisoformat(row["payment_date"])
        > REFERENCE_DATE
        for row in payments
    )

    validate(
        "Purchases before player signup",
        purchases_before_signup,
        0
    )

    validate(
        "Payment date discrepancies",
        mismatched_payment_dates,
        0
    )

    validate(
        "Future-dated purchases",
        future_purchases,
        0
    )

    validate(
        "Future-dated signups",
        future_signups,
        0
    )

    validate(
        "Future-dated payments",
        future_payments,
        0
    )


def validate_financial_integrity(
    purchases,
    payments
):
    print_section("FINANCIAL RECONCILIATION")

    payment_totals = defaultdict(int)
    payment_counts = Counter()
    payment_methods = defaultdict(set)

    for row in payments:
        purchase_id = row["purchase_id"]

        payment_totals[purchase_id] += int(
            row["amount_cents"]
        )

        payment_counts[purchase_id] += 1

        payment_methods[purchase_id].add(
            row["payment_method"]
        )

    discrepancies = sum(
        int(row["purchase_amount_cents"])
        != payment_totals[row["purchase_id"]]
        for row in purchases
    )

    missing_payments = sum(
        payment_counts[row["purchase_id"]] == 0
        for row in purchases
    )

    single_payment_purchases = sum(
        payment_counts[row["purchase_id"]] == 1
        for row in purchases
    )

    split_payment_purchases = sum(
        payment_counts[row["purchase_id"]] == 2
        for row in purchases
    )

    invalid_payment_counts = sum(
        payment_counts[row["purchase_id"]] not in {1, 2}
        for row in purchases
    )

    duplicate_split_methods = sum(
        payment_counts[row["purchase_id"]] == 2
        and len(payment_methods[row["purchase_id"]]) != 2
        for row in purchases
    )

    total_purchase_cents = sum(
        int(row["purchase_amount_cents"])
        for row in purchases
    )

    total_payment_cents = sum(
        int(row["amount_cents"])
        for row in payments
    )

    validate(
        "Purchase/payment amount discrepancies",
        discrepancies,
        0
    )

    validate(
        "Purchases without payments",
        missing_payments,
        0
    )

    validate(
        "Single-payment purchases",
        single_payment_purchases,
        3500
    )

    validate(
        "Split-payment purchases",
        split_payment_purchases,
        1500
    )

    validate(
        "Purchases with invalid payment counts",
        invalid_payment_counts,
        0
    )

    validate(
        "Split purchases using duplicate payment methods",
        duplicate_split_methods,
        0
    )

    validate(
        "Total financial reconciliation difference (cents)",
        total_purchase_cents - total_payment_cents,
        0
    )

    print()
    print(f"Total purchase amount: {total_purchase_cents:,} cents")
    print(f"Total payment amount:  {total_payment_cents:,} cents")


def validate_date_coverage(purchases):
    print_section("DATE COVERAGE")

    purchase_dates = [
        date.fromisoformat(row["purchase_date"])
        for row in purchases
    ]

    historical_count = sum(
        purchase_date < date(2026, 1, 1)
        for purchase_date in purchase_dates
    )

    recent_start = REFERENCE_DATE - timedelta(days=2)

    recent_count = sum(
        recent_start <= purchase_date <= REFERENCE_DATE
        for purchase_date in purchase_dates
    )

    validate(
        "At least 100 historical purchases",
        historical_count >= 100,
        True
    )

    validate(
        "At least 100 recent purchases",
        recent_count >= 100,
        True
    )

    print()
    print(f"Earliest purchase date: {min(purchase_dates)}")
    print(f"Latest purchase date:   {max(purchase_dates)}")
    print(f"Historical purchases:   {historical_count:,}")
    print(f"Recent purchases:       {recent_count:,}")


def main():
    print("GamerData source data validation")
    print(f"Reference date: {REFERENCE_DATE}")

    players = load_csv("players.csv")
    purchases = load_csv("purchases.csv")
    payments = load_csv("payments.csv")

    datasets = {
        "players": players,
        "purchases": purchases,
        "payments": payments
    }

    validate_record_counts(datasets)
    validate_primary_keys(datasets)
    validate_required_fields(datasets)

    validate_referential_integrity(
        players, purchases, payments
    )

    validate_business_rules(
        players, purchases, payments
    )

    validate_chronological_integrity(
        players, purchases, payments
    )

    validate_financial_integrity(
        purchases, payments
    )

    validate_date_coverage(purchases)

    print_distribution(
        "ACCOUNT TYPE DISTRIBUTION",
        [row["account_type"] for row in players]
    )

    print_distribution(
        "COUNTRY DISTRIBUTION",
        [row["country"] for row in players]
    )

    print_distribution(
        "PRODUCT TYPE DISTRIBUTION",
        [row["product_type"] for row in purchases]
    )

    print_distribution(
        "PAYMENT METHOD DISTRIBUTION",
        [row["payment_method"] for row in payments]
    )

    print_section("VALIDATION SUMMARY")

    passed = sum(validation_results)
    total = len(validation_results)
    failed = total - passed

    print(f"Total validations: {total}")
    print(f"Passed: {passed}")
    print(f"Failed: {failed}")

    if failed:
        print("Source data validation FAILED.")
        return 1

    print("All source data validations passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
