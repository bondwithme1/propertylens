-- Mart: monthly house prices
-- One row per month x district x property type.

{{ config(materialized='table') }}

with sales as (

    select * from {{ ref('int_land_registry__price_paid') }}
    where is_standard_sale   -- normal market sales only (category A)

)

select
    transfer_month,
    district,
    property_type,
    count(*)                    as sales_count,
    median(price_gbp)           as median_price_gbp,
    round(avg(price_gbp))       as avg_price_gbp,
    min(price_gbp)              as min_price_gbp,
    max(price_gbp)              as max_price_gbp
from sales
group by transfer_month, district, property_type
