{{ config(
    unique_key='transaction_id',
    incremental_strategy='merge'
) }}

with staged as (
    select * from {{ ref('stg_land_registry__price_paid') }}
    {% if is_incremental() %}
    where _loaded_at > (select max(_loaded_at) from {{ this }})
    {% endif %}
),

latest as (
    select *
    from staged
    qualify row_number() over (
        partition by transaction_id
        order by _loaded_at desc
    ) = 1
)

select
    transaction_id,
    price_gbp,
    date_of_transfer,
    postcode,
    property_type,
    is_new_build,
    tenure,
    paon,
    saon,
    street,
    locality,
    town_city,
    district,
    county,
    ppd_category_type,
    record_status,
    record_status = 'D'  as is_deleted,
    _source_file,
    _loaded_at,
    current_timestamp()  as _updated_at
from latest
