-- One row per reporting organisation identifier. The name comes from the IATI registry when the
-- identifier is registered there, otherwise from the name the activities use most often.
with names as (
    select reporting_org_ref, reporting_org_name, reporting_org_type, count(*) as n,
           row_number() over (partition by reporting_org_ref order by count(*) desc, reporting_org_name) as rn
    from {{ ref('stg_iati__activities') }}
    where reporting_org_ref is not null
    group by 1, 2, 3
)
select
    n.reporting_org_ref,
    coalesce(p.publisher_name, n.reporting_org_name) as publisher_name,
    p.publisher as registry_name,
    coalesce(n.reporting_org_type, p.organisation_type) as organisation_type,
    coalesce(o.name, 'Not given') as organisation_type_name,
    case
        when coalesce(n.reporting_org_type, p.organisation_type) in ('10', '11', '15') then 'Governments and public agencies'
        when coalesce(n.reporting_org_type, p.organisation_type) = '40' then 'Multilateral organisations'
        when coalesce(n.reporting_org_type, p.organisation_type) in ('21', '22', '23', '24') then 'NGOs'
        when coalesce(n.reporting_org_type, p.organisation_type) = '60' then 'Foundations'
        when coalesce(n.reporting_org_type, p.organisation_type) in ('70', '71', '72', '73') then 'Private sector'
        when coalesce(n.reporting_org_type, p.organisation_type) = '30' then 'Public-private partnerships'
        when coalesce(n.reporting_org_type, p.organisation_type) = '80' then 'Academic and research'
        else 'Other'
    end as publisher_group,
    p.hq_country
from names n
left join {{ ref('stg_iati__publishers') }} p on p.organisation_identifier = n.reporting_org_ref
left join {{ ref('stg_iati__codelists') }} o on o.codelist = 'OrganisationType' and o.code = coalesce(n.reporting_org_type, p.organisation_type)
where n.rn = 1
