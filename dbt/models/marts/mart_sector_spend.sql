-- Net spending split across DAC sector categories by each activity's sector percentages.
select
    y.year,
    y.reporting_org_ref,
    y.publisher_name,
    y.publisher_group,
    y.finance_group,
    g.sector_group,
    g.category_name as sector,
    sum(y.net_usd * s.share) as net_usd
from {{ ref('mart_spend_yearly') }} y
join {{ ref('int_activity_sector_shares') }} s using (iati_identifier)
join {{ ref('sector_groups') }} g on g.category_code = s.category_code
group by 1, 2, 3, 4, 5, 6, 7
