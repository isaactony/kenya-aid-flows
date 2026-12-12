{{ config(materialized='table') }}

-- Every transaction of every Kenyan activity, typed. IATI 1.x letter codes are mapped to the 2.x numbers.
-- value_text keeps the value as published so that unparseable amounts can be reported, not dropped.
with t as (
    select
        a.iati_identifier,
        a.default_currency,
        a.default_finance_type,
        a.default_flow_type,
        f.*
    from {{ ref('stg_iati__activities') }} a,
    xmltable('/iati-activity/transaction' passing a.activity_xml columns
        transaction_number      for ordinality,
        type_code               text path 'transaction-type[1]/@code',
        transaction_date_text   text path 'transaction-date[1]/@iso-date',
        value_text              text path 'normalize-space(value[1])',
        value_currency          text path 'value[1]/@currency',
        value_date_text         text path 'value[1]/@value-date',
        provider_org_ref        text path 'normalize-space(provider-org[1]/@ref)',
        provider_activity_id    text path 'normalize-space(provider-org[1]/@provider-activity-id)',
        provider_org_name_n     text path 'normalize-space(provider-org[1]/narrative[1])',
        provider_org_name_t     text path 'normalize-space(provider-org[1])',
        receiver_org_ref        text path 'normalize-space(receiver-org[1]/@ref)',
        receiver_activity_id    text path 'normalize-space(receiver-org[1]/@receiver-activity-id)',
        receiver_org_type       text path 'receiver-org[1]/@type',
        receiver_org_name_n     text path 'normalize-space(receiver-org[1]/narrative[1])',
        receiver_org_name_t     text path 'normalize-space(receiver-org[1])',
        recipient_country_code  text path 'recipient-country[1]/@code',
        n_recipient_countries   int  path 'count(recipient-country)',
        finance_type_code       text path 'finance-type[1]/@code',
        flow_type_code          text path 'flow-type[1]/@code',
        sector_code             text path 'sector[1]/@code',
        sector_vocabulary       text path 'sector[1]/@vocabulary'
    ) f
)
select
    t.iati_identifier,
    t.transaction_number::int as transaction_number,
    coalesce(l.transaction_type::text, nullif(trim(t.type_code), '')) as transaction_type,
    case when t.transaction_date_text ~ '^\d{4}-\d{2}-\d{2}' then left(t.transaction_date_text, 10)::date end as transaction_date,
    case when t.value_date_text ~ '^\d{4}-\d{2}-\d{2}' then left(t.value_date_text, 10)::date end as value_date,
    t.value_text,
    case when t.value_text ~ '^[-+]?(\d+\.?\d*|\.\d+)$' then t.value_text::numeric end as value,
    upper(coalesce(nullif(trim(t.value_currency), ''), t.default_currency)) as currency,
    nullif(t.provider_org_ref, '') as provider_org_ref,
    nullif(t.provider_activity_id, '') as provider_activity_id,
    {{ clean_text("coalesce(nullif(t.provider_org_name_n, ''), nullif(t.provider_org_name_t, ''))") }} as provider_org_name,
    nullif(t.receiver_org_ref, '') as receiver_org_ref,
    nullif(t.receiver_activity_id, '') as receiver_activity_id,
    nullif(t.receiver_org_type, '') as receiver_org_type,
    {{ clean_text("coalesce(nullif(t.receiver_org_name_n, ''), nullif(t.receiver_org_name_t, ''))") }} as receiver_org_name,
    upper(nullif(t.recipient_country_code, '')) as recipient_country_code,
    t.n_recipient_countries,
    coalesce(nullif(trim(t.finance_type_code), ''), t.default_finance_type) as finance_type,
    coalesce(nullif(trim(t.flow_type_code), ''), t.default_flow_type) as flow_type,
    nullif(t.sector_code, '') as sector_code,
    nullif(t.sector_vocabulary, '') as sector_vocabulary
from t
left join {{ ref('legacy_transaction_types') }} l on l.code = upper(t.type_code)
