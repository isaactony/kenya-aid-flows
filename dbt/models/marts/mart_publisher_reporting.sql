-- How completely each publisher describes the money it spends in Kenya, weighted by that money: how much
-- of it is placed in a county, has a DAC sector, states Kenya's share, and names a receiver.
with spend as (
    select reporting_org_ref, sum(gross_usd) as gross_usd, sum(net_usd) as net_usd from {{ ref('mart_spend_yearly') }} group by 1
),
activity as (
    select
        a.reporting_org_ref,
        sum(a.net_usd) filter (where a.geography = 'Named counties') as county_usd,
        sum(a.net_usd) filter (where a.main_sector_group <> 'Not given') as sector_usd,
        sum(a.net_usd) filter (where a.kenya_share_method <> 'Split equally, no percentage') as share_stated_usd,
        count(*) filter (where a.net_usd <> 0) as spending_activities,
        max(a.last_updated) as last_updated
    from {{ ref('mart_activities') }} a
    group by 1
),
receivers as (
    select reporting_org_ref,
           sum(kenya_usd) filter (where transaction_type = '3') as disbursed_usd,
           sum(kenya_usd) filter (where transaction_type = '3' and (receiver_org_ref is not null or receiver_org_name is not null)) as receiver_named_usd,
           sum(kenya_usd) filter (where transaction_type = '3' and receiver_activity_id is not null) as receiver_activity_usd
    from {{ ref('int_spend_transactions') }}
    group by 1
)
select
    p.reporting_org_ref,
    p.publisher_name,
    p.publisher_group,
    s.net_usd,
    s.gross_usd,
    a.spending_activities,
    coalesce(a.county_usd, 0) / nullif(s.net_usd, 0) as share_in_counties,
    coalesce(a.sector_usd, 0) / nullif(s.net_usd, 0) as share_with_sector,
    coalesce(r.receiver_named_usd, 0) / nullif(r.disbursed_usd, 0) as share_disbursed_with_receiver,
    coalesce(r.receiver_activity_usd, 0) / nullif(r.disbursed_usd, 0) as share_disbursed_traceable,
    a.last_updated
from spend s
join {{ ref('int_publishers') }} p using (reporting_org_ref)
left join activity a using (reporting_org_ref)
left join receivers r using (reporting_org_ref)
where s.gross_usd > 0
