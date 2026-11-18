"""EPC extractor: fetch domestic EPC certificates for postcodes sold in our target areas."""

import io
import logging
import os
import time

import boto3
import pandas as pd
import requests
from dotenv import load_dotenv

from ingestion.common.bronze import write_bronze

load_dotenv()

BUCKET = "propertylens-bronze-abiodun"
PRICE_PAID_PREFIX = "source=land_registry/entity=price_paid/"
TARGET_DISTRICTS = ["BARNET", "COVENTRY"]
API_URL = "https://api.get-energy-performance-data.communities.gov.uk/api/domestic/search"
PAUSE_SECONDS = 0.2  # be polite to a free government API
LIMIT = None          # test with 20 postcodes first; set to None to fetch all

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger(__name__)


def latest_price_paid_postcodes() -> list[str]:
    """Read the newest Price Paid file in bronze and return postcodes in our target areas."""
    s3 = boto3.client("s3")
    objects = s3.list_objects_v2(Bucket=BUCKET, Prefix=PRICE_PAID_PREFIX).get("Contents", [])
    files = [o for o in objects if o["Key"].endswith(".parquet")]
    if not files:
        raise RuntimeError("No Price Paid file in bronze - run the Price Paid extractor first")

    latest = max(files, key=lambda o: o["LastModified"])
    log.info("Reading postcodes from s3://%s/%s", BUCKET, latest["Key"])
    body = s3.get_object(Bucket=BUCKET, Key=latest["Key"])["Body"].read()

    df = pd.read_parquet(io.BytesIO(body), columns=["postcode", "district"])
    df = df[df["district"].isin(TARGET_DISTRICTS)]

    postcodes = df["postcode"].dropna().str.strip()
    postcodes = postcodes[postcodes != ""]  # throw away empty postcodes
    return sorted(postcodes.unique())


def fetch_postcode(session: requests.Session, postcode: str) -> list[dict]:
    """Fetch every certificate for one postcode, following pages until there are none left."""
    records, page = [], 1
    while page:
        r = session.get(API_URL, params={"postcode": postcode, "page": page}, timeout=30)
        if r.status_code in (400, 404):  # bad or unknown postcode: skip it
            return records
        if r.status_code == 429:  # too many requests: wait, then retry
            log.warning("Rate limited, waiting 10 seconds")
            time.sleep(10)
            continue
        r.raise_for_status()

        body = r.json()
        data = body.get("data")
        if not isinstance(data, list):  # e.g. {"error": "No certificates could be found"}
            return records

        records.extend(data)
        page = body.get("pagination", {}).get("nextPage")
        time.sleep(PAUSE_SECONDS)
    return records


def main() -> None:
    postcodes = latest_price_paid_postcodes()
    if LIMIT:
        postcodes = postcodes[:LIMIT]
    log.info("Fetching EPC for %d postcodes in %s", len(postcodes), TARGET_DISTRICTS)

    session = requests.Session()
    session.headers.update({
        "Authorization": f"Bearer {os.environ['EPC_API_TOKEN']}",
        "Accept": "application/json",
    })

    all_records = []
    for i, postcode in enumerate(postcodes, start=1):
        all_records.extend(fetch_postcode(session, postcode))
        if i % 10 == 0 or i == len(postcodes):
            log.info("%d/%d postcodes done, %d certificates so far", i, len(postcodes), len(all_records))

    if not all_records:
        log.warning("No certificates found - nothing written")
        return

    df = pd.DataFrame(all_records).astype("string")  # keep values raw, as text
    write_bronze(df, bucket=BUCKET, source="epc", entity="certificates", source_file=API_URL)


if __name__ == "__main__":
    main()