with source as (
    select * from {{ source('land_registry', 'price_paid') }}
)

select
    trim(transaction_id, '{}')                                     as transaction_id,
    try_to_number(price)                                           as price_gbp,
    try_to_timestamp(date_of_transfer, 'YYYY-MM-DD HH24:MI')::date as date_of_transfer,
    nullif(trim(postcode), '')                                     as postcode,
    case property_type
        when 'D' then 'Detached'
        when 'S' then 'Semi-detached'
        when 'T' then 'Terraced'
        when 'F' then 'Flat/Maisonette'
        when 'O' then 'Other'
    end                                                            as property_type,
    old_new = 'Y'                                                  as is_new_build,
    case duration
        when 'F' then 'Freehold'
        when 'L' then 'Leasehold'
    end                                                            as tenure,
    nullif(trim(paon), '')                                         as paon,
    nullif(trim(saon), '')                                         as saon,
    nullif(trim(street), '')                                       as street,
    nullif(trim(locality), '')                                     as locality,
    nullif(trim(town_city), '')                                    as town_city,
    nullif(trim(district), '')                                     as district,
    nullif(trim(county), '')                                       as county,
    ppd_category_type,
    record_status,
    _source_file,
    _loaded_at
from source
