-- Every Kenyan activity with its net spending in the analysis years, where it says the money went and
-- its largest sector.
with spend as (
    select iati_identifier,
           sum(net_usd) as net_usd,
           sum(net_usd) filter (where finance_group = 'Grant') as grant_usd,
           sum(net_usd) filter (where finance_group = 'Loan') as loan_usd,
           sum(passed_on_usd) as passed_on_usd
    from {{ ref('mart_spend_yearly') }}
    group by 1
),
main_sector as (
    select distinct on (s.iati_identifier) s.iati_identifier, g.sector_group, g.category_name
    from {{ ref('int_activity_sector_shares') }} s
    join {{ ref('sector_groups') }} g on g.category_code = s.category_code
    order by s.iati_identifier, s.share desc, g.category_code
)
select
    a.iati_identifier,
    a.reporting_org_ref,
    p.publisher_name,
    p.publisher_group,
    a.title,
    a.status_code,
    a.is_humanitarian,
    a.hierarchy,
    a.last_updated,
    k.kenya_share_method,
    g.geography,
    g.n_counties,
    m.sector_group as main_sector_group,
    m.category_name as main_sector,
    coalesce(s.net_usd, 0) as net_usd,
    coalesce(s.grant_usd, 0) as grant_usd,
    coalesce(s.loan_usd, 0) as loan_usd,
    coalesce(s.passed_on_usd, 0) as passed_on_usd
from {{ ref('stg_iati__activities') }} a
left join {{ ref('int_publishers') }} p using (reporting_org_ref)
left join {{ ref('int_activity_kenya_share') }} k using (iati_identifier)
left join {{ ref('int_activity_geography') }} g using (iati_identifier)
left join main_sector m using (iati_identifier)
left join spend s using (iati_identifier)
