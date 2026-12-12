-- Money one publisher passes to another (or between its own activities), by year and how the link is made.
select
    s.year,
    s.reporting_org_ref as from_ref,
    pf.publisher_name as from_publisher,
    s.receiving_publisher_ref as to_ref,
    pt.publisher_name as to_publisher,
    s.passed_on_to as link,
    sum(s.kenya_usd) as usd,
    count(*) as transactions
from {{ ref('int_spend_transactions') }} s
left join {{ ref('int_publishers') }} pf on pf.reporting_org_ref = s.reporting_org_ref
left join {{ ref('int_publishers') }} pt on pt.reporting_org_ref = s.receiving_publisher_ref
where s.passed_on_to is not null
group by 1, 2, 3, 4, 5, 6
