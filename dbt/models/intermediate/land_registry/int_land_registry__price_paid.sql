-- Intermediate: Land Registry sales ready for analysis and matching
-- Removes deleted records, adds month, postcode district and a combined address.

{{ config(materialized='table') }}

with sales as (

    select * from {{ ref('stg_land_registry__price_paid') }}

)

select
    transaction_id,
    price_gbp,
    transfer_date,
    date_trunc('month', transfer_date)                               as transfer_month,

    postcode,
    split_part(postcode, ' ', 1)                                     as postcode_district,  -- e.g. NW7
    saon,
    paon,
    street,
    locality,
    town_city,
    district,
    county,
    -- one address line, skipping empty parts (used for matching with EPC later)
    array_to_string(array_construct_compact(saon, paon, street), ' ') as address_line,

    property_type,
    is_new_build,
    tenure,
    ppd_category = 'A'                                               as is_standard_sale,

    batch_id,
    ingested_at,
    source_file

from sales
where coalesce(record_status, 'A') <> 'D'   -- drop sales Land Registry has deleted
