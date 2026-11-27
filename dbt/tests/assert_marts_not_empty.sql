-- Fails (returns a row) if any mart is empty.
-- Column tests like not_null pass on empty tables, so we check row counts explicitly.
select 'fct_monthly_prices' as empty_model
from (select count(*) as n from {{ ref('fct_monthly_prices') }}) where n = 0
union all
select 'fct_price_by_energy_band'
from (select count(*) as n from {{ ref('fct_price_by_energy_band') }}) where n = 0
union all
select 'fct_rental_yield'
from (select count(*) as n from {{ ref('fct_rental_yield') }}) where n = 0
