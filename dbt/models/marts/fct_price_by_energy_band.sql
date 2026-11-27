-- Mart: do energy-efficient homes sell for more?
-- Matched standard sales, by area, EPC band and property type.

{{ config(materialized='table') }}

select
    district,
    energy_band,
    property_type,
    count(*)                 as sales_count,
    median(price_gbp)        as median_price_gbp,
    round(avg(price_gbp))    as avg_price_gbp
from {{ ref('int_sales_epc_matched') }}
where is_matched
  and is_standard_sale
group by district, energy_band, property_type
