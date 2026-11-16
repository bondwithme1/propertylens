select
    date_trunc('month', date_of_transfer)  as sale_month,
    county,
    district,
    property_type,
    count(*)                               as sales_count,
    round(avg(price_gbp))                  as avg_price_gbp,
    median(price_gbp)                      as median_price_gbp,
    min(price_gbp)                         as min_price_gbp,
    max(price_gbp)                         as max_price_gbp
from {{ ref('int_land_registry__price_paid') }}
where not is_deleted
  and ppd_category_type = 'A'
group by all
