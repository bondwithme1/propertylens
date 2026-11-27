-- Mart: rental yield per agency property
-- Last 12 months of completed booking revenue vs the local median sale price
-- (same postcode district and property type, last 3 years of standard sales).

{{ config(materialized='table') }}

with revenue as (
    select
        property_id,
        sum(nights * nightly_rate)   as revenue_last_12m_gbp,
        sum(nights)                  as nights_booked_last_12m
    from {{ ref('stg_agency_pg__bookings') }}
    where status = 'completed'
      and check_in >= dateadd(year, -1, current_date)
    group by property_id
),

local_prices as (
    select
        postcode_district,
        property_type,
        median(price_gbp)  as local_median_price_gbp,
        count(*)           as local_sales_count
    from {{ ref('int_land_registry__price_paid') }}
    where is_standard_sale
      and transfer_date >= dateadd(year, -3, current_date)
    group by postcode_district, property_type
)

select
    p.property_id,
    p.address_line1,
    p.town,
    p.postcode,
    p.postcode_district,
    p.property_type,
    p.bedrooms,
    r.revenue_last_12m_gbp,
    r.nights_booked_last_12m,
    round(r.nights_booked_last_12m / 365 * 100, 1)                              as occupancy_pct,
    lp.local_median_price_gbp,
    lp.local_sales_count,
    round(r.revenue_last_12m_gbp / nullif(lp.local_median_price_gbp, 0) * 100, 2) as gross_yield_pct
from {{ ref('stg_agency_pg__properties') }} p
left join revenue r
    on r.property_id = p.property_id
left join local_prices lp
    on  lp.postcode_district = p.postcode_district
    and lp.property_type     = p.property_type
