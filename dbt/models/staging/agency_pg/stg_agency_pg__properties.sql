-- Staging: agency properties, latest version of each property
with source as (
    select * from {{ source('agency_pg', 'properties') }}
),
cleaned as (
    select
        try_to_number(raw:property_id::string)                      as property_id,
        nullif(trim(raw:address_line1::string), '')                 as address_line1,
        nullif(trim(raw:address_line2::string), '')                 as address_line2,
        nullif(trim(raw:address_line3::string), '')                 as address_line3,
        nullif(trim(raw:town::string), '')                          as town,
        nullif(upper(trim(raw:postcode::string)), '')               as postcode,
        split_part(upper(trim(raw:postcode::string)), ' ', 1)       as postcode_district,
        -- align with Land Registry naming
        case raw:property_type::string
            when 'semi' then 'semi_detached'
            else raw:property_type::string
        end                                                         as property_type,
        try_to_number(raw:bedrooms::string)                         as bedrooms,
        try_to_timestamp_tz(raw:created_at::string)                 as created_at,
        try_to_timestamp_tz(raw:updated_at::string)                 as updated_at,
        raw:_ingested_at::timestamp_ntz                             as ingested_at,
        _file_name                                                  as source_file
    from source
)
select * from cleaned
qualify row_number() over (partition by property_id order by updated_at desc, ingested_at desc) = 1
