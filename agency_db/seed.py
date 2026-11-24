"""Seed the simulated lettings agency database.

properties -> real addresses taken from EPC data in bronze (Barnet and Coventry)
guests     -> made-up people (Faker)
bookings   -> made-up stays, back to back, no overlaps
"""

import io
import os
import random
from datetime import date, timedelta

import boto3
import pandas as pd
import psycopg
from dotenv import load_dotenv
from faker import Faker

load_dotenv()
random.seed(42)                 # same "random" data every run
fake = Faker("en_GB")
Faker.seed(42)

BUCKET = "propertylens-bronze-abiodun"
EPC_PREFIX = "source=epc/entity=certificates/"
PROPERTIES_PER_AREA = 100
NUM_GUESTS = 400
BASE_NIGHTLY_RATE = {"BARNET": 120, "COVENTRY": 70}  # £ per night for a 1-bed


def tidy(value):
    """Agency staff type addresses in Title Case, unlike the EPC register."""
    return value.title() if isinstance(value, str) else None


def load_real_addresses() -> pd.DataFrame:
    s3 = boto3.client("s3")
    objects = s3.list_objects_v2(Bucket=BUCKET, Prefix=EPC_PREFIX).get("Contents", [])
    files = [o for o in objects if o["Key"].endswith(".parquet")]
    latest = max(files, key=lambda o: o["LastModified"])
    body = s3.get_object(Bucket=BUCKET, Key=latest["Key"])["Body"].read()

    cols = ["addressLine1", "addressLine2", "addressLine3", "postTown", "postcode", "council"]
    df = pd.read_parquet(io.BytesIO(body), columns=cols)
    df = df.dropna(subset=["addressLine1", "postcode", "postTown"])  # some EPCs have no town
    df = df.drop_duplicates(subset=["addressLine1", "addressLine2", "addressLine3", "postcode"])
    df["area"] = df["council"].str.upper()
    df = df[df["area"].isin(BASE_NIGHTLY_RATE)]

    # pick 100 random addresses per area
    return pd.concat(
        g.sample(min(len(g), PROPERTIES_PER_AREA), random_state=42)
        for _, g in df.groupby("area")
    )


def guess_type_and_beds(address_line1: str) -> tuple[str, int]:
    if "flat" in address_line1.lower() or "apartment" in address_line1.lower():
        return "flat", random.choice([1, 1, 2, 2, 3])
    kind = random.choices(["terraced", "semi", "detached"], weights=[50, 35, 15])[0]
    return kind, random.choice([2, 3, 3, 4, 5])


def main() -> None:
    addresses = load_real_addresses()
    print(f"Using {len(addresses)} real addresses")

    conn = psycopg.connect(
        host="localhost",
        port=os.environ["AGENCY_PG_PORT"],
        dbname=os.environ["AGENCY_PG_DB"],
        user=os.environ["AGENCY_PG_USER"],
        password=os.environ["AGENCY_PG_PASSWORD"],
    )
    with conn, conn.cursor() as cur:
        # start clean each time we seed
        cur.execute("TRUNCATE bookings, guests, properties RESTART IDENTITY CASCADE")

        # 1. properties
        properties = []  # (property_id, area, bedrooms)
        for row in addresses.itertuples():
            ptype, beds = guess_type_and_beds(row.addressLine1)
            cur.execute(
                """INSERT INTO properties
                   (address_line1, address_line2, address_line3, town, postcode, property_type, bedrooms)
                   VALUES (%s, %s, %s, %s, %s, %s, %s) RETURNING property_id""",
                (tidy(row.addressLine1), tidy(row.addressLine2), tidy(row.addressLine3),
                 tidy(row.postTown), row.postcode, ptype, beds),
            )
            properties.append((cur.fetchone()[0], row.area, beds))

        # 2. guests (example.com emails, so no real addresses are ever used)
        guest_ids = []
        for i in range(1, NUM_GUESTS + 1):
            first, last = fake.first_name(), fake.last_name()
            cur.execute(
                "INSERT INTO guests (first_name, last_name, email) VALUES (%s, %s, %s) RETURNING guest_id",
                (first, last, f"{first}.{last}.{i}@example.com".lower()),
            )
            guest_ids.append(cur.fetchone()[0])

        # 3. bookings: back to back over the last year and the next 2 months
        today = date.today()
        num_bookings = 0
        for property_id, area, beds in properties:
            day = today - timedelta(days=365)
            while day < today + timedelta(days=60):
                day += timedelta(days=random.randint(2, 30))        # empty gap
                nights = random.randint(2, 10)
                check_in, check_out = day, day + timedelta(days=nights)
                rate = BASE_NIGHTLY_RATE[area] + 30 * (beds - 1)
                rate = round(rate * random.uniform(0.85, 1.20), 2)

                if check_in > today:
                    status = "confirmed"
                else:
                    status = random.choices(["completed", "cancelled"], weights=[90, 10])[0]

                cur.execute(
                    """INSERT INTO bookings
                       (property_id, guest_id, check_in, check_out, nightly_rate, status)
                       VALUES (%s, %s, %s, %s, %s, %s)""",
                    (property_id, random.choice(guest_ids), check_in, check_out, rate, status),
                )
                num_bookings += 1
                day = check_out

    print(f"Seeded {len(properties)} properties, {len(guest_ids)} guests, {num_bookings} bookings")


if __name__ == "__main__":
    main()