-- Every transaction in US dollars and the part of it that is for Kenya. Amounts are converted at the
-- World Bank annual rate for the year of the transaction. A transaction that names its own recipient
-- country is either all Kenya or none of it. Otherwise the activity's Kenya share applies.
with t as (
    select
        t.*,
        extract(year from t.transaction_date)::int as year
    from {{ ref('stg_iati__transactions') }} t
)
select
    t.iati_identifier,
    t.transaction_number,
    t.transaction_type,
    t.transaction_date,
    t.year,
    t.value,
    t.value_text,
    t.currency,
    t.finance_type,
    t.flow_type,
    r.lcu_per_usd,
    t.value / r.lcu_per_usd as value_usd,
    case
        when t.recipient_country_code is not null then (t.recipient_country_code = 'KE')::int::numeric
        else coalesce(s.kenya_share, 0)
    end as kenya_share,
    case when t.recipient_country_code is not null then 'Transaction names its country' else s.kenya_share_method end as kenya_share_method,
    t.value / r.lcu_per_usd * case
        when t.recipient_country_code is not null then (t.recipient_country_code = 'KE')::int::numeric
        else coalesce(s.kenya_share, 0)
    end as kenya_usd,
    t.provider_org_ref,
    t.provider_activity_id,
    t.provider_org_name,
    t.receiver_org_ref,
    t.receiver_activity_id,
    t.receiver_org_type,
    t.receiver_org_name
from t
left join {{ ref('int_activity_kenya_share') }} s using (iati_identifier)
left join {{ ref('int_fx_rates') }} r on r.currency = t.currency and r.year = t.year
