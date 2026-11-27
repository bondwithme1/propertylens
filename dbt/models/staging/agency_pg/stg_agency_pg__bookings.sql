-- Staging: agency bookings, latest version of each booking
with source as (
    select * from {{ source('agency_pg', 'bookings') }}
),
cleaned as (
    select
        try_to_number(raw:booking_id::string)                       as booking_id,
        try_to_number(raw:property_id::string)                      as property_id,
        try_to_number(raw:guest_id::string)                         as guest_id,
        try_to_date(raw:check_in::string)                           as check_in,
        try_to_date(raw:check_out::string)                          as check_out,
        datediff('day', try_to_date(raw:check_in::string),
                        try_to_date(raw:check_out::string))         as nights,
        try_to_decimal(raw:nightly_rate::string, 10, 2)             as nightly_rate,
        raw:status::string                                          as status,
        try_to_timestamp_tz(raw:created_at::string)                 as created_at,
        try_to_timestamp_tz(raw:updated_at::string)                 as updated_at,
        raw:_ingested_at::timestamp_ntz                             as ingested_at,
        _file_name                                                  as source_file
    from source
)
select * from cleaned
-- booking 10 was cancelled after the first load: keep its newest version only
qualify row_number() over (partition by booking_id order by updated_at desc, ingested_at desc) = 1
