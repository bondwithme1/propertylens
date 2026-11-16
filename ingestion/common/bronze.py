import io
import logging
import uuid
from datetime import datetime, timezone

import boto3
import pandas as pd

log = logging.getLogger(__name__)


def bronze_key(source: str, entity: str, batch_id: str, ingested_at: datetime) -> str:
    return (
        f"source={source}/entity={entity}/"
        f"ingest_date={ingested_at:%Y-%m-%d}/batch_id={batch_id}/"
        f"{entity}.parquet"
    )


def write_bronze(df: pd.DataFrame, *, bucket: str, source: str, entity: str, source_file: str) -> str:
    """Add standard metadata columns and land the batch in S3 as Parquet."""
    batch_id = uuid.uuid4().hex
    ingested_at = datetime.now(timezone.utc)
    key = bronze_key(source, entity, batch_id, ingested_at)

    df = df.assign(
        _source=source,
        _ingested_at=pd.Timestamp(ingested_at),
        _batch_id=batch_id,
        _source_file=source_file,
    )

    buf = io.BytesIO()
    df.to_parquet(buf, index=False)
    boto3.client("s3").put_object(Bucket=bucket, Key=key, Body=buf.getvalue())
    log.info("Wrote %d rows to s3://%s/%s", len(df), bucket, key)
    return key
