-- Staging: EPC domestic certificates
-- One row per certificate, cleaned and typed.

with source as (

    select * from {{ source('epc', 'certificates') }}

),

cleaned as (

    select
        raw:certificateNumber::string                                   as certificate_number,
        regexp_replace(raw:uprn::string, '\\.0$', '')                   as uprn,  -- unique property number

        -- address (EPC style: up to 4 free-text lines)
        nullif(trim(raw:addressLine1::string), '')                      as address_line1,
        nullif(trim(raw:addressLine2::string), '')                      as address_line2,
        nullif(trim(raw:addressLine3::string), '')                      as address_line3,
        nullif(trim(raw:addressLine4::string), '')                      as address_line4,
        array_to_string(array_construct_compact(
            nullif(trim(raw:addressLine1::string), ''),
            nullif(trim(raw:addressLine2::string), ''),
            nullif(trim(raw:addressLine3::string), '')
        ), ' ')                                                         as address_line,
        nullif(upper(trim(raw:postcode::string)), '')                   as postcode,
        nullif(trim(raw:postTown::string), '')                          as post_town,
        nullif(trim(raw:council::string), '')                           as council,
        nullif(trim(raw:constituency::string), '')                      as constituency,

        -- the energy rating itself
        upper(trim(raw:currentEnergyEfficiencyBand::string))           as energy_band,
        try_to_date(left(raw:registrationDate::string, 10))             as registration_date,
        raw:schemaType::string                                          as schema_type,

        -- lineage
        raw:_batch_id::string                                           as batch_id,
        raw:_ingested_at::timestamp_ntz                                 as ingested_at,
        _file_name                                                      as source_file

    from source

)

select *
from cleaned
-- if the same certificate arrives in more than one batch, keep the newest
qualify row_number() over (partition by certificate_number order by ingested_at desc) = 1
