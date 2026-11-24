"""Agency Postgres extractor: copy new and changed rows to bronze using an updated_at watermark."""

import json
import logging
import os
from datetime import datetime

import boto3
import pandas as pd
import psycopg
from dotenv import load_dotenv
from psycopg import sql

from ingestion.common.bronze import write_bronze

load_dotenv()

BUCKET = "propertylens-bronze-abiodun"
TABLES = ["properties", "guests", "bookings"]
STATE_KEY = "_state/agency_pg/watermarks.json"   # where the bookmarks are kept
START_OF_TIME = "1970-01-01T00:00:00+00:00"      # first run: take everything

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger(__name__)


def load_watermarks(s3) -> dict:
    try:
        body = s3.get_object(Bucket=BUCKET, Key=STATE_KEY)["Body"].read()
        return json.loads(body)
    except s3.exceptions.NoSuchKey:
        return {}  # first ever run


def save_watermarks(s3, watermarks: dict) -> None:
    s3.put_object(Bucket=BUCKET, Key=STATE_KEY, Body=json.dumps(watermarks, indent=2).encode())


def extract_table(conn, table: str, since: datetime) -> pd.DataFrame:
    query = sql.SQL("SELECT * FROM {} WHERE updated_at > %s ORDER BY updated_at").format(
        sql.Identifier(table)
    )
    with conn.cursor() as cur:
        cur.execute(query, (since,))
        columns = [col.name for col in cur.description]
        rows = cur.fetchall()
    return pd.DataFrame(rows, columns=columns)


def main() -> None:
    s3 = boto3.client("s3")
    watermarks = load_watermarks(s3)

    conn = psycopg.connect(
        host="localhost",
        port=os.environ["AGENCY_PG_PORT"],
        dbname=os.environ["AGENCY_PG_DB"],
        user=os.environ["AGENCY_PG_USER"],
        password=os.environ["AGENCY_PG_PASSWORD"],
    )
    with conn:
        for table in TABLES:
            since = datetime.fromisoformat(watermarks.get(table, START_OF_TIME))
            df = extract_table(conn, table, since)

            if df.empty:
                log.info("%s: no new or changed rows since %s", table, since)
                continue

            new_watermark = df["updated_at"].max()

            # 1. land the rows first...
            write_bronze(
                df.astype("string"),  # keep values raw, as text
                bucket=BUCKET,
                source="agency_pg",
                entity=table,
                source_file=f"postgres://agency/public.{table}",
            )
            # 2. ...then move the bookmark forward
            watermarks[table] = new_watermark.isoformat()
            save_watermarks(s3, watermarks)
            log.info("%s: %d rows extracted, watermark now %s", table, len(df), watermarks[table])


if __name__ == "__main__":
    main()