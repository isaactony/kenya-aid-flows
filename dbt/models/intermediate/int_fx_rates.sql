-- Units of each currency per US dollar, by calendar year, from the World Bank's official annual average
-- exchange rates. The euro uses the euro area's rate. Special drawing rights, which the African Development
-- Bank and IFAD report in, use the IMF's annual average. The US dollar is 1 in every year.
select c.currency, f.year, f.lcu_per_usd
from {{ ref('currency_countries') }} c
join {{ ref('stg_worldbank__fx') }} f on f.country = c.country
union all
select 'USD', y, 1 from generate_series(2000, 2026) y
union all
select 'XDR', year, sdr_per_usd from {{ ref('stg_imf__sdr') }}
