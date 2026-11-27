-- Intermediate: match Land Registry sales to EPC certificates
-- Price Paid has no property ID, so we match on postcode + house number/name (+ flat).

{{ config(materialized='table') }}

with sales as (
    select
        *,
        nullif(trim(regexp_replace(upper(paon), '[^A-Z0-9]+', ' ')), '') as paon_norm,
        nullif(trim(regexp_replace(upper(saon), '[^A-Z0-9]+', ' ')), '') as saon_norm
    from {{ ref('int_land_registry__price_paid') }}
    where district in ('BARNET', 'COVENTRY')   -- the areas we fetched EPC for
),

epc as (
    select
        certificate_number,
        uprn,
        postcode,
        energy_band,
        registration_date,
        -- padded with spaces so we can match whole words only ("1" must not match "10")
        ' ' || trim(regexp_replace(upper(address_line), '[^A-Z0-9]+', ' ')) || ' ' as address_norm
    from {{ ref('stg_epc__certificates') }}
),

candidates as (
    select
        s.transaction_id, s.price_gbp, s.transfer_date, s.transfer_month,
        s.district, s.postcode, s.postcode_district, s.property_type, s.tenure,
        s.is_new_build, s.is_standard_sale, s.address_line as sale_address, s.saon_norm,
        e.certificate_number, e.uprn, e.energy_band, e.registration_date
    from sales s
    left join epc e
        on  e.postcode = s.postcode
        and s.paon_norm is not null
        and e.address_norm like '% ' || s.paon_norm || ' %'
        and (s.saon_norm is null or e.address_norm like '% ' || s.saon_norm || ' %')
)

select
    transaction_id, price_gbp, transfer_date, transfer_month, district,
    postcode, postcode_district, property_type, tenure, is_new_build, is_standard_sale,
    sale_address, certificate_number, uprn, energy_band, registration_date,
    case
        when certificate_number is null then 'unmatched'
        when saon_norm is not null      then 'paon_and_saon'
        else 'paon_only'
    end                                  as match_method,
    certificate_number is not null       as is_matched
from candidates
-- one row per sale: prefer the latest certificate on or before the sale date
qualify row_number() over (
    partition by transaction_id
    order by (registration_date <= transfer_date) desc nulls last,
             registration_date desc nulls last
) = 1
