{{ config(materialized='table', indexes=[{'columns': ['geom'], 'type': 'gist'}]) }}

select
    c.county_code,
    c.county_name,
    b.pcode,
    b.source_code,
    st_makevalid(st_geomfromtext(b.geometry_wkt, 4326)) as geom
from {{ source('raw', 'admin_boundaries') }} b
join {{ ref('counties') }} c on c.county_code = right(b.source_code, 3)::int
