select
    c.county_code,
    k.county_name,
    g.sector_group,
    y.finance_group,
    sum(y.net_usd * c.county_share * s.share) as placed_usd
from {{ ref('mart_spend_yearly') }} y
join {{ ref('int_activity_counties') }} c using (iati_identifier)
join {{ ref('int_activity_sector_shares') }} s using (iati_identifier)
join {{ ref('sector_groups') }} g on g.category_code = s.category_code
join {{ ref('counties') }} k on k.county_code = c.county_code
group by 1, 2, 3, 4
