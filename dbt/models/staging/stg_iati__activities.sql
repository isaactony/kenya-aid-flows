{{ config(materialized='table') }}

-- One row per IATI activity that involves Kenya. When the same identifier is published in more than one
-- dataset, the copy with the latest last-updated-datetime wins and the others are reported as duplicates.
with parsed as (
    select
        a.dataset,
        a.position::int as position,
        a.iati_version,
        a.activity_xml::xml as x
    from {{ source('raw', 'iati_activities') }} a
    where xml_is_well_formed_document(a.activity_xml)
),
fields as (
    select
        p.dataset,
        p.position,
        p.iati_version,
        f.*,
        p.x
    from parsed p,
    xmltable('/iati-activity' passing p.x columns
        iati_identifier      text path 'normalize-space(iati-identifier[1])',
        last_updated_text    text path '@last-updated-datetime',
        default_currency     text path '@default-currency',
        hierarchy_text       text path '@hierarchy',
        humanitarian_text    text path '@humanitarian',
        reporting_org_ref    text path 'normalize-space(reporting-org[1]/@ref)',
        reporting_org_type   text path 'reporting-org[1]/@type',
        reporting_org_name_n text path 'normalize-space(reporting-org[1]/narrative[1])',
        reporting_org_name_t text path 'normalize-space(reporting-org[1])',
        title_n              text path 'normalize-space(title[1]/narrative[1])',
        title_t              text path 'normalize-space(title[1])',
        status_code          text path 'activity-status[1]/@code',
        finance_type_code    text path 'default-finance-type[1]/@code',
        flow_type_code       text path 'default-flow-type[1]/@code',
        aid_type_code        text path 'default-aid-type[1]/@code',
        kenya_pct_text       text path 'recipient-country[@code="KE" or @code="ke"][1]/@percentage',
        n_countries          int  path 'count(recipient-country)',
        n_regions            int  path 'count(recipient-region)',
        n_transactions       int  path 'count(transaction)',
        n_locations          int  path 'count(location)',
        n_sectors            int  path 'count(sector)',
        activity_has_kenya   boolean path 'count(recipient-country[@code="KE" or @code="ke"]) > 0'
    ) f
),
ranked as (
    select
        *,
        row_number() over (partition by iati_identifier order by last_updated_text desc nulls last, dataset, position) as copy_rank,
        count(*) over (partition by iati_identifier) as copies
    from fields
)
select
    iati_identifier,
    dataset,
    position,
    iati_version,
    case when last_updated_text ~ '^\d{4}-\d{2}-\d{2}' then left(last_updated_text, 10)::date end as last_updated,
    upper(nullif(trim(default_currency), '')) as default_currency,
    coalesce(nullif(hierarchy_text, '')::int, 1) as hierarchy,
    humanitarian_text in ('1', 'true') as is_humanitarian,
    nullif(reporting_org_ref, '') as reporting_org_ref,
    nullif(reporting_org_type, '') as reporting_org_type,
    {{ clean_text("coalesce(nullif(reporting_org_name_n, ''), nullif(reporting_org_name_t, ''))") }} as reporting_org_name,
    {{ clean_text("coalesce(nullif(title_n, ''), nullif(title_t, ''))") }} as title,
    nullif(status_code, '') as status_code,
    nullif(trim(finance_type_code), '') as default_finance_type,
    nullif(trim(flow_type_code), '') as default_flow_type,
    nullif(trim(aid_type_code), '') as default_aid_type,
    case when kenya_pct_text ~ '^\s*\d+(\.\d+)?\s*$' then trim(kenya_pct_text)::numeric end as kenya_percentage,
    n_countries,
    n_regions,
    n_transactions,
    n_locations,
    n_sectors,
    activity_has_kenya,
    copies,
    x as activity_xml
from ranked
where copy_rank = 1
