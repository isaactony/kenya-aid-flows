-- How each activity's money divides between DAC sector categories. Five-digit purpose codes roll up to
-- their three-digit category. Publishers put sectors either on the activity, with percentages, or on each
-- transaction. Activity percentages are rescaled to sum to one, or shared equally when none are given.
-- When the activity has no DAC sector, the split follows its spending transactions' sectors, weighted
-- by their value in dollars. Activities with neither get one row of 'Not given'.
with activity_dac as (
    select
        s.iati_identifier,
        case when s.vocabulary = '1' then c.category when s.vocabulary = '2' then s.sector_code end as category_code,
        s.percentage
    from {{ ref('stg_iati__sectors') }} s
    left join {{ ref('stg_iati__codelists') }} c on c.codelist = 'Sector' and c.code = s.sector_code
    where s.vocabulary in ('1', '2')
),
activity_summed as (
    select iati_identifier, category_code, sum(percentage) as percentage, count(*) as n
    from activity_dac
    where category_code is not null
    group by 1, 2
),
activity_shares as (
    select
        iati_identifier,
        category_code,
        case when sum(percentage) over (partition by iati_identifier) > 0
             then coalesce(percentage, 0) / sum(percentage) over (partition by iati_identifier)
             else n::numeric / sum(n) over (partition by iati_identifier) end as share,
        'Activity' as sector_source
    from activity_summed
),
transaction_dac as (
    select
        t.iati_identifier,
        case when coalesce(t.sector_vocabulary, '1') = '1' then c.category
             when t.sector_vocabulary = '2' then t.sector_code end as category_code,
        abs(u.value_usd) as weight
    from {{ ref('stg_iati__transactions') }} t
    join {{ ref('int_transactions_usd') }} u using (iati_identifier, transaction_number)
    left join {{ ref('stg_iati__codelists') }} c on c.codelist = 'Sector' and c.code = t.sector_code
    where t.transaction_type in ('3', '4')
      and t.sector_code is not null
      and coalesce(t.sector_vocabulary, '1') in ('1', '2')
      and t.iati_identifier not in (select iati_identifier from activity_shares)
),
transaction_shares as (
    select
        iati_identifier,
        category_code,
        sum(weight) / nullif(sum(sum(weight)) over (partition by iati_identifier), 0) as share,
        'Transactions' as sector_source
    from transaction_dac
    where category_code is not null and weight > 0
    group by 1, 2
),
shares as (
    select * from activity_shares
    union all
    select * from transaction_shares where share is not null
)
select a.iati_identifier, coalesce(s.category_code, '000') as category_code, coalesce(s.share, 1) as share,
       coalesce(s.sector_source, 'Not given') as sector_source
from {{ ref('stg_iati__activities') }} a
left join shares s using (iati_identifier)
