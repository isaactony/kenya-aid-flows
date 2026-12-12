select
    p.reporting_org_ref,
    p.publisher_name,
    p.registry_name,
    p.organisation_type_name,
    p.publisher_group,
    p.hq_country,
    count(a.iati_identifier) as kenyan_activities,
    max(a.last_updated) as last_updated
from {{ ref('int_publishers') }} p
left join {{ ref('stg_iati__activities') }} a using (reporting_org_ref)
group by 1, 2, 3, 4, 5, 6
