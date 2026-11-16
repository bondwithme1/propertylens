import io
import logging
import os

import pandas as pd
import requests
from dotenv import load_dotenv

from ingestion.common.bronze import write_bronze

load_dotenv()

URL = "http://prod2.publicdata.landregistry.gov.uk.s3-website-eu-west-1.amazonaws.com/pp-monthly-update-new-version.csv"
COLUMNS = [
    "transaction_id", "price", "date_of_transfer", "postcode", "property_type",
    "old_new", "duration", "paon", "saon", "street", "locality", "town_city",
    "district", "county", "ppd_category_type", "record_status",
]

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger(__name__)


def extract(url: str) -> pd.DataFrame:
    resp = requests.get(url, timeout=120)
    resp.raise_for_status()
    if not resp.content:
        raise ValueError("Source returned an empty file")

    df = pd.read_csv(
        io.BytesIO(resp.content), header=None, dtype=str,
        keep_default_na=False, encoding_errors="replace",
    )
    if df.shape[1] != len(COLUMNS):
        raise ValueError(f"Expected {len(COLUMNS)} columns, got {df.shape[1]}")
    df.columns = COLUMNS
    return df


def main() -> None:
    bucket = os.environ["BRONZE_BUCKET"]
    log.info("Downloading %s", URL)
    df = extract(URL)
    log.info("Validated %d rows", len(df))
    write_bronze(
        df, bucket=bucket, source="land_registry", entity="price_paid",
        source_file=URL.rsplit("/", 1)[-1],
    )


if __name__ == "__main__":
    main()
