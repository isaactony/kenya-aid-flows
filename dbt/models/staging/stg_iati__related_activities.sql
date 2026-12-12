{{ config(materialized='table') }}

-- Links between activities. Type 1 is a parent, 2 a child, 3 a sibling, 4 a co-funded and 5 a third-party activity.
select
    a.iati_identifier,
    nullif(normalize(trim(f.ref)), '') as related_identifier,
    f.type_code as relation_type
from {{ ref('stg_iati__activities') }} a,
xmltable('/iati-activity/related-activity' passing a.activity_xml columns
    ref        text path '@ref',
    type_code  text path '@type'
) f
