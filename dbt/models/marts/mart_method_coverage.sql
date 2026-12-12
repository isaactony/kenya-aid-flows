-- How much of the spending each step of the method touches: how Kenya's share was worked out, how
-- locations were placed in counties, and where sectors came from.
select 'Kenya share' as step, kenya_share_method as method, count(distinct iati_identifier) as activities, sum(kenya_usd) as usd
from {{ ref('int_transactions_usd') }}
where transaction_type in ('3', '4') and year between {{ var('first_year') }} and {{ var('last_year') }}
group by 1, 2
union all
select 'Location', l.placed_by, count(distinct l.iati_identifier), null
from {{ ref('int_location_counties') }} l
group by 1, 2
union all
select 'Sector', s.sector_source, count(distinct s.iati_identifier), sum(y.net_usd * s.share)
from {{ ref('int_activity_sector_shares') }} s
join {{ ref('mart_spend_yearly') }} y using (iati_identifier)
group by 1, 2
