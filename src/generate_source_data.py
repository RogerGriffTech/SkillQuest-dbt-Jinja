
import argparse
import csv
import random
from datetime import date, timedelta
from pathlib import Path


# Configuration
RANDOM_SEED = 42

PLAYER_COUNT = 1000
PURCHASE_COUNT = 5000
SPLIT_PURCHASE_COUNT = 1500

PROJECT_ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = PROJECT_ROOT / "data"

HISTORICAL_START = date(2025, 1, 1)

COUNTRIES = [
    "USA", "Canada", "United Kingdom", "Germany",
    "France", "Japan", "Australia", "Brazil",
    "South Korea", "Mexico"
]

COUNTRY_WEIGHTS = [
    30, 10, 12, 8, 7, 10, 5, 7, 6, 5
]

USERNAME_PREFIXES = [
    "Shadow", "Pixel", "Nova", "Frost", "Cyber",
    "Dragon", "Neon", "Storm", "Phantom", "Iron",
    "Cosmic", "Ghost", "Thunder", "Dark", "Silver"
]

USERNAME_SUFFIXES = [
    "Knight", "Hunter", "Strike", "Blade", "Wolf",
    "Rider", "Wizard", "Slayer", "Ninja", "Ranger",
    "Phoenix", "Titan", "Warrior", "Mage", "Scout"
]

PRODUCT_TYPES = [
    "game", "dlc", "in_game_item", "subscription"
]

PRODUCT_WEIGHTS = [40, 25, 25, 10]

PRODUCT_CATALOG = {
    "game": [
        "Galactic Odyssey",
        "Frozen Kingdom",
        "Cyber Revolution",
        "Shadow Realms",
        "Dragon Chronicles",
        "Neon Racers",
        "Empire Rising",
        "Lost Horizons"
    ],
    "dlc": [
        "Galactic Odyssey: Outer Worlds",
        "Frozen Kingdom: Winterfall",
        "Cyber Revolution: Uprising",
        "Shadow Realms: Dark Awakening",
        "Dragon Chronicles: Ancient Fire"
    ],
    "in_game_item": [
        "Dragon Armor",
        "Neon Weapon Skin",
        "Legendary Sword",
        "Mystic Mount",
        "Premium Loot Chest",
        "Golden Shield"
    ],
    "subscription": [
        "GamerData Plus",
        "GamerData Premium Pass",
        "GamerData Monthly Membership"
    ]
}

PRODUCT_PRICE_RANGES = {
    "game": (999, 7999),
    "dlc": (499, 3999),
    "in_game_item": (99, 1999),
    "subscription": (999, 1999)
}

PAYMENT_METHODS = [
    "paypal",
    "credit_card",
    "debit_card",
    "gift_card",
    "digital_wallet"
]

PAYMENT_WEIGHTS = [35, 25, 20, 12, 8]


def random_date(start_date, end_date):
    days = (end_date - start_date).days

    return start_date + timedelta(
        days=random.randint(0, days)
    )


def generate_players(reference_date):
    players = []

    account_types = (
        ["FREE"] * 800
        + ["PREMIUM"] * 200
    )

    random.shuffle(account_types)

    for index in range(1, PLAYER_COUNT + 1):
        username = (
            random.choice(USERNAME_PREFIXES)
            + random.choice(USERNAME_SUFFIXES)
            + str(index).zfill(4)
        )

        signup_date = random_date(
            HISTORICAL_START,
            reference_date - timedelta(days=30)
        )

        players.append({
            "player_id": f"PL{index:04d}",
            "username": username,
            "country": random.choices(
                COUNTRIES,
                weights=COUNTRY_WEIGHTS,
                k=1
            )[0],
            "account_type": account_types[index - 1],
            "signup_date": signup_date
        })

    return players


def generate_purchases(players, reference_date):
    purchases = []

    historical_players = [
        player for player in players
        if player["signup_date"] < date(2026, 1, 1)
    ]

    for index in range(1, PURCHASE_COUNT + 1):

        # Guarantee recent and historical purchase coverage.
        if index <= 100:
            player = random.choice(players)

            purchase_date = random_date(
                reference_date - timedelta(days=2),
                reference_date
            )

        elif index <= 200:
            player = random.choice(historical_players)

            purchase_date = random_date(
                player["signup_date"],
                date(2025, 12, 31)
            )

        else:
            player = random.choice(players)

            purchase_date = random_date(
                player["signup_date"],
                reference_date
            )

        product_type = random.choices(
            PRODUCT_TYPES,
            weights=PRODUCT_WEIGHTS,
            k=1
        )[0]

        product_name = random.choice(
            PRODUCT_CATALOG[product_type]
        )

        min_price, max_price = (
            PRODUCT_PRICE_RANGES[product_type]
        )

        purchase_amount_cents = random.randrange(
            min_price,
            max_price + 1,
            100
        )

        purchases.append({
            "purchase_id": f"PU{index:05d}",
            "player_id": player["player_id"],
            "product_name": product_name,
            "product_type": product_type,
            "purchase_date": purchase_date,
            "purchase_amount_cents": purchase_amount_cents
        })

    return purchases


def select_payment_method(exclude=None):
    methods = [
        method for method in PAYMENT_METHODS
        if method != exclude
    ]

    weights = [
        PAYMENT_WEIGHTS[PAYMENT_METHODS.index(method)]
        for method in methods
    ]

    return random.choices(
        methods,
        weights=weights,
        k=1
    )[0]


def generate_payments(purchases):
    payments = []

    split_purchase_ids = set(
        random.sample(
            [purchase["purchase_id"] for purchase in purchases],
            SPLIT_PURCHASE_COUNT
        )
    )

    payment_index = 1

    for purchase in purchases:
        purchase_id = purchase["purchase_id"]
        purchase_amount = purchase["purchase_amount_cents"]

        first_method = select_payment_method()

        if purchase_id in split_purchase_ids:

            first_amount = random.randint(
                1,
                purchase_amount - 1
            )

            second_amount = purchase_amount - first_amount

            second_method = select_payment_method(
                exclude=first_method
            )

            payment_parts = [
                (first_method, first_amount),
                (second_method, second_amount)
            ]

        else:
            payment_parts = [
                (first_method, purchase_amount)
            ]

        for payment_method, amount_cents in payment_parts:
            payments.append({
                "payment_id": f"PM{payment_index:05d}",
                "purchase_id": purchase_id,
                "payment_method": payment_method,
                "amount_cents": amount_cents,
                "payment_date": purchase["purchase_date"],
                "payment_status": "COMPLETED"
            })

            payment_index += 1

    return payments


def write_csv(filename, records):
    output_path = OUTPUT_DIR / filename

    with output_path.open(
        mode="w",
        newline="",
        encoding="utf-8"
    ) as csv_file:

        writer = csv.DictWriter(
            csv_file,
            fieldnames=list(records[0].keys())
        )

        writer.writeheader()
        writer.writerows(records)

    print(
        f"Generated {len(records):,} records: "
        f"{output_path.name}"
    )


def main():
    parser = argparse.ArgumentParser(
        description="Generate GamerData synthetic source data"
    )

    parser.add_argument(
        "--reference-date",
        type=date.fromisoformat,
        default=date.today()
    )

    args = parser.parse_args()
    reference_date = args.reference_date

    if reference_date < date(2026, 1, 3):
        parser.error(
            "Reference date must be on or after 2026-01-03."
        )

    random.seed(RANDOM_SEED)

    OUTPUT_DIR.mkdir(
        parents=True,
        exist_ok=True
    )

    print("GamerData source data generation")
    print(f"Random seed: {RANDOM_SEED}")
    print(f"Reference date: {reference_date}")
    print("-" * 50)

    players = generate_players(reference_date)

    purchases = generate_purchases(
        players,
        reference_date
    )

    payments = generate_payments(purchases)

    write_csv("players.csv", players)
    write_csv("purchases.csv", purchases)
    write_csv("payments.csv", payments)

    total_records = (
        len(players)
        + len(purchases)
        + len(payments)
    )

    print("-" * 50)
    print(f"Total records generated: {total_records:,}")
    print("Source data generation completed successfully.")


if __name__ == "__main__":
    main()
