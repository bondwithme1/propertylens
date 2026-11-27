#!/usr/bin/env bash
# PropertyLens: run the whole pipeline end to end
set -euo pipefail          # stop at the first error
cd "$(dirname "$0")"       # always run from the project root

echo "== 1/4 Make sure the agency database is running"
docker compose --env-file .env -f agency_db/docker-compose.yml up -d

echo "== 2/4 Extract all three sources into S3 bronze"
uv run python -m ingestion.land_registry.price_paid   # Price Paid
uv run python -m ingestion.epc                       # EPC (uses Price Paid postcodes, so it runs second)
uv run python -m ingestion.agency_pg                 # agency Postgres, incremental

echo "== 3/4 Load new bronze files into Snowflake RAW"
(cd dbt && uv run dbt run-operation load_raw)

echo "== 4/4 Transform and test with dbt"
(cd dbt && uv run dbt build)

echo "== Pipeline finished successfully"
