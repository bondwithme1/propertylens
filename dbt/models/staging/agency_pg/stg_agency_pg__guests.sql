-- Staging: agency guests, latest version of each guest
with source as (
    select * from {{ source('agency_pg', 'guests') }}
),
cleaned as (
    select
        try_to_number(raw:guest_id::string)             as guest_id,
        nullif(trim(raw:first_name::string), '')        as first_name,
        nullif(trim(raw:last_name::string), '')         as last_name,
        lower(trim(raw:email::string))                  as email,
        try_to_timestamp_tz(raw:created_at::string)     as created_at,
        try_to_timestamp_tz(raw:updated_at::string)     as updated_at,
        raw:_ingested_at::timestamp_ntz                 as ingested_at
    from source
)
select * from cleaned
qualify row_number() over (partition by guest_id order by updated_at desc, ingested_at desc) = 1
