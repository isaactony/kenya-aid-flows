{{ config(materialized='table') }}

-- Locations given for each activity: a point (as "latitude longitude"), a name, and the codes that say
-- whether the place is where the activity happens or where its beneficiaries live.
select
    a.iati_identifier,
    f.location_number::int as location_number,
    coalesce(nullif(f.name_n, ''), nullif(f.name_t, '')) as location_name,
    nullif(f.pos, '') as point_pos,
    case when f.pos ~ '^\s*-?\d+(\.\d+)?[ ,]+-?\d+(\.\d+)?\s*$'
        then split_part(regexp_replace(trim(f.pos), '[ ,]+', ' ', 'g'), ' ', 1)::numeric end as latitude,
    case when f.pos ~ '^\s*-?\d+(\.\d+)?[ ,]+-?\d+(\.\d+)?\s*$'
        then split_part(regexp_replace(trim(f.pos), '[ ,]+', ' ', 'g'), ' ', 2)::numeric end as longitude,
    nullif(f.reach, '') as location_reach,
    nullif(f.exactness, '') as exactness,
    nullif(f.location_class, '') as location_class,
    nullif(f.admin_code, '') as admin_code,
    nullif(f.admin_vocabulary, '') as admin_vocabulary,
    nullif(f.admin_level, '') as admin_level
from {{ ref('stg_iati__activities') }} a,
xmltable('/iati-activity/location' passing a.activity_xml columns
    location_number   for ordinality,
    name_n            text path 'normalize-space(name[1]/narrative[1])',
    name_t            text path 'normalize-space(name[1])',
    pos               text path 'normalize-space(point[1]/pos[1])',
    reach             text path 'location-reach[1]/@code',
    exactness         text path 'exactness[1]/@code',
    location_class    text path 'location-class[1]/@code',
    admin_code        text path 'administrative[1]/@code',
    admin_vocabulary  text path 'administrative[1]/@vocabulary',
    admin_level       text path 'administrative[1]/@level'
) f
