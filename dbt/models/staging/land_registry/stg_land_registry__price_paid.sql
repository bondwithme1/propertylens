-- Staging: HM Land Registry Price Paid
-- One row per sale, cleaned and typed. Codes turned into readable values.

with source as (

    select * from {{ source('land_registry', 'price_paid') }}

),

cleaned as (

    select
        -- IDs and money
        replace(replace(raw:transaction_id::string, '{', ''), '}', '')   as transaction_id,
        try_to_number(raw:price::string)                                 as price_gbp,
        try_to_date(left(raw:date_of_transfer::string, 10))              as transfer_date,

        -- address (Land Registry style: flat = SAON, house number/name = PAON)
        nullif(upper(trim(raw:postcode::string)), '')                    as postcode,
        nullif(trim(raw:saon::string), '')                               as saon,
        nullif(trim(raw:paon::string), '')                               as paon,
        nullif(trim(raw:street::string), '')                             as street,
        nullif(trim(raw:locality::string), '')                           as locality,
        nullif(trim(raw:town_city::string), '')                          as town_city,
        nullif(trim(raw:district::string), '')                           as district,
        nullif(trim(raw:county::string), '')                             as county,

        -- codes -> readable values
        case raw:property_type::string
            when 'D' then 'detached'
            when 'S' then 'semi_detached'
            when 'T' then 'terraced'
            when 'F' then 'flat'
            when 'O' then 'other'
        end                                                              as property_type,
        raw:old_new::string = 'Y'                                        as is_new_build,
        case raw:duration::string
            when 'F' then 'freehold'
            when 'L' then 'leasehold'
        end                                                              as tenure,
        raw:ppd_category_type::string                                         as ppd_category,
        raw:record_status::string                                        as record_status,

        -- lineage
        raw:_batch_id::string                                            as batch_id,
        raw:_ingested_at::timestamp_ntz                                  as ingested_at,
        _file_name                                                       as source_file

    from source

)

select *
from cleaned
-- if the same sale arrives in more than one batch, keep the newest version
qualify row_number() over (partition by transaction_id order by ingested_at desc) = 1