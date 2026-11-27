# PropertyLens: UK Property Data Platform

An end-to-end ELT pipeline that integrates **three UK property data sources** (a file, an API and a database) into Snowflake, and models them with dbt to answer two questions:

1. **Do energy-efficient homes sell for more?** (sale prices by EPC rating)
2. **What rental yield do short-let properties earn?** (booking revenue vs local sale prices)

![dbt lineage](docs/lineage.png)

## Architecture

| Layer | Tooling |
|---|---|
| Infrastructure | Terraform: S3 buckets, IAM role for Snowflake, Snowflake provider with key-pair service user, remote state in S3 with versioning and locking |
| Extraction | Python (uv): one extractor per source, all writing through a shared `write_bronze()` helper |
| Storage | S3 bronze: `source=/entity=/ingest_date=/batch_id=` partitions, Parquet, standard metadata columns |
| Loading | Snowflake storage integration + external stage, `COPY INTO` (idempotent; run via `dbt run-operation load_raw`) |
| Transformation | dbt on Snowflake: staging, intermediate, marts, with schema and singular tests |

## Sources

| Source | Type | Load pattern | Volume (first run) |
|---|---|---|---|
| HM Land Registry Price Paid | Monthly CSV file | Full monthly file; A/C/D change flags handled in dbt | 98,103 sales |
| EPC domestic certificates | Paginated REST API (bearer token) | Postcodes from Price Paid sales in Barnet and Coventry; follows pagination, handles 400/404/429 | 30,576 certificates across 824 postcodes |
| Lettings agency | PostgreSQL in Docker (**simulated**) | Incremental, using an `updated_at` watermark stored in S3; trigger-maintained `updated_at` | 200 properties, 400 guests, 3,965 bookings |

The agency database is simulated: property addresses are real (taken from EPC), while guests and bookings are synthetic. It exists to demonstrate incremental database extraction.

## dbt models

| Layer | Models |
|---|---|
| Staging | `stg_land_registry__price_paid`, `stg_epc__certificates`, `stg_agency_pg__properties`, `stg_agency_pg__guests`, `stg_agency_pg__bookings` |
| Intermediate | `int_land_registry__price_paid` (deleted sales removed, address line, postcode district), `int_sales_epc_matched` (sale ↔ EPC certificate valid at time of sale) |
| Marts | `fct_monthly_prices`, `fct_price_by_energy_band`, `fct_rental_yield` |

**Tests:** unique and not-null keys, accepted values (property type, tenure, EPC band, booking status, match method), a relationships test (bookings → properties), and a singular test asserting no mart is empty.

## Key design decisions

- **ELT, not ETL:** extractors don't join or transform; bronze is a raw, replayable copy of each source.
- **Standardise before landing, integrate after:** every source lands with the same layout and metadata, and all joining happens in dbt.
- **Entity resolution in dbt:** Price Paid has no property ID, so sales are matched to EPC certificates on postcode + house number/name (+ flat), choosing the latest certificate on or before the sale date.
- **Idempotent reruns:** `COPY INTO` skips files already loaded, and staging models keep the latest version of each record by ID.

## Data quality findings

- The Land Registry `prod.` download URL is dead; `prod2.` works.
- Some Price Paid sales have blank postcodes, so they are skipped before calling the EPC API.
- Some EPC certificates lack `postTown`, and some towns are misspelt in the register (for example "Lonodn").
- About 500 EPC certificates have no UPRN, and 8,154 properties have multiple certificates (up to 20).
- A wrong field name once silently emptied a mart, and column tests still passed, which is why `assert_marts_not_empty` exists.

## Running it

```bash
# 1. Infrastructure
cd infra && terraform init && terraform apply

# 2. Agency database
docker compose --env-file .env -f agency_db/docker-compose.yml up -d
docker exec -i propertylens-agency-db psql -U agency -d agency < agency_db/schema.sql
uv run python agency_db/seed.py

# 3. Whole pipeline (extract, load, transform, test)
./run_pipeline.sh
```

Requires a `.env` (see `.env.example`), AWS credentials, and a Snowflake key at `~/.snowflake/terraform_key.p8`.

## Limitations and next steps

- Address matching uses postcode + house number/flat; adding a street check or fuzzy scoring would improve it.
- Rental yields are illustrative, because bookings are synthetic.
- Snowflake loading runs under the transformer role; a separate LOADER role would follow least privilege.
- Orchestration: an Airflow DAG (`orchestration/propertylens_dag.py`) is designed but not yet deployed. `run_pipeline.sh` runs the same steps in order.
- Some Snowflake objects (database, stage, integration) were created by hand and could be imported into Terraform.

## Data licences

Contains HM Land Registry data © Crown copyright and database right. Licensed under the Open Government Licence v3.0. EPC data from the Energy Performance of Buildings Register.
