-- Money spent on Kenya: disbursements (type 3) and expenditures (type 4) dated in the analysis years.
--
-- Aid often passes through several organisations that each publish to IATI, so adding up everyone's
-- disbursements counts the same money more than once. A disbursement is treated as passed on, and left
-- out of net spending, when it goes to another publisher that reports its own spending in Kenya in these
-- years: either to a named activity of theirs, or to an organisation identifier that publishes one.
with t as (
    select t.*, a.reporting_org_ref
    from {{ ref('int_transactions_usd') }} t
    join {{ ref('stg_iati__activities') }} a using (iati_identifier)
    where t.transaction_type in ('3', '4')
      and t.year between {{ var('first_year') }} and {{ var('last_year') }}
),
spending_activities as (
    select distinct iati_identifier, reporting_org_ref from t
),
spending_publishers as (
    select distinct reporting_org_ref from t where reporting_org_ref is not null
)
select
    t.iati_identifier,
    t.transaction_number,
    t.reporting_org_ref,
    t.transaction_type,
    t.year,
    t.currency,
    t.value,
    t.value_usd,
    t.kenya_share,
    t.kenya_share_method,
    t.kenya_usd,
    case
        when left(t.finance_type, 1) = '1' and length(t.finance_type) = 3 then 'Grant'
        when left(t.finance_type, 1) = '4' and length(t.finance_type) = 3 then 'Loan'
        when left(t.finance_type, 1) = '5' and length(t.finance_type) = 3 then 'Equity'
        when t.finance_type is null then 'Not given'
        else 'Other'
    end as finance_group,
    t.finance_type,
    t.flow_type,
    t.receiver_org_ref,
    t.receiver_org_name,
    t.receiver_activity_id,
    case
        when t.transaction_type = '3' and ra.iati_identifier is not null and ra.reporting_org_ref = t.reporting_org_ref
            then 'To another activity of the same publisher'
        when t.transaction_type = '3' and ra.iati_identifier is not null
            then 'To an activity of another publisher'
        when t.transaction_type = '3' and rp.reporting_org_ref is not null and t.receiver_org_ref <> t.reporting_org_ref
            then 'To another publisher, no activity named'
    end as passed_on_to,
    coalesce(ra.reporting_org_ref, rp.reporting_org_ref) as receiving_publisher_ref
from t
left join spending_activities ra on ra.iati_identifier = t.receiver_activity_id
left join spending_publishers rp on rp.reporting_org_ref = t.receiver_org_ref and ra.iati_identifier is null
