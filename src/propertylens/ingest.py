import csv
import logging
import tempfile
from datetime import date
from pathlib import Path
import boto3
import requests

URL = "http://prod2.publicdata.landregistry.gov.uk.s3-website-eu-west-1.amazonaws.com/pp-monthly-update-new-version.csv"
BUCKET = "propertylens-bronze-abiodun"
EXPECTED_COLUMNS = 16

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger(__name__)


def download(url: str, dest: Path) -> None:
    with requests.get(url, stream=True, timeout=60) as r:
        r.raise_for_status()
        with open(dest, "wb") as f:
            for chunk in r.iter_content(chunk_size=1024 * 1024):
                f.write(chunk)


def validate(path: Path) -> int:
    if path.stat().st_size == 0:
        raise ValueError("Downloaded file is empty")
    rows = 0
    with open(path, newline="", encoding="utf-8", errors="replace") as f:
        for row in csv.reader(f):
            rows += 1
            if len(row) != EXPECTED_COLUMNS:
                raise ValueError(f"Row {rows} has {len(row)} columns, expected {EXPECTED_COLUMNS}")
    return rows


def main() -> None:
    key = f"price_paid/load_date={date.today().isoformat()}/pp-monthly-update.csv"
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "pp.csv"
        log.info("Downloading %s", URL)
        download(URL, path)
        rows = validate(path)
        log.info("Validated %d rows, %d bytes", rows, path.stat().st_size)
        boto3.client("s3").upload_file(str(path), BUCKET, key)
        log.info("Uploaded to s3://%s/%s", BUCKET, key)


if __name__ == "__main__":
    main()