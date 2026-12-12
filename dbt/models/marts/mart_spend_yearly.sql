-- Spending on Kenya by activity, year and kind of finance, in US dollars. Gross spending counts every
-- disbursement and expenditure. Net spending leaves out money passed on to another publisher who reports
-- spending it, so that each dollar is counted once.
select
    s.iati_identifier,
    s.reporting_org_ref,
    p.publisher_name,
    p.publisher_group,
    s.year,
    s.finance_group,
    sum(s.kenya_usd) as gross_usd,
    coalesce(sum(s.kenya_usd) filter (where s.passed_on_to is not null), 0) as passed_on_usd,
    coalesce(sum(s.kenya_usd) filter (where s.passed_on_to is null), 0) as net_usd,
    count(*) as transactions
from {{ ref('int_spend_transactions') }} s
left join {{ ref('int_publishers') }} p using (reporting_org_ref)
group by 1, 2, 3, 4, 5, 6
