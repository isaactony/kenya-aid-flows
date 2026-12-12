-- Each activity location placed in a county: by its point when the point falls inside Kenya, otherwise
-- by its name, matched to a county name (as a whole word) or to one of the aliases in the seed.
-- Some publishers put "Kenya" at one country-centre point (1N 38E is the usual one), which lands in
-- Samburu, Meru or Isiolo. A coordinate where at least 40% of the named locations (project codes
-- such as "KE - 419705-4" do not count as names) are just "Kenya"
-- is treated as a country-centre point, and locations there count as Kenya as a whole unless their
-- name gives a county.
with locations as (
    select
        l.*,
        case when l.latitude between -90 and 90 and l.longitude between -180 and 180
             then st_setsrid(st_makepoint(l.longitude::float, l.latitude::float), 4326) end as geom,
        lower(regexp_replace(coalesce(l.location_name, ''), '[^A-Za-z'' -]', ' ', 'g')) as name_clean
    from {{ ref('stg_iati__locations') }} l
),
centre_points as (
    select lat, lon
    from (
        select
            round(latitude::numeric, 3) as lat,
            round(longitude::numeric, 3) as lon,
            trim(regexp_replace(name_clean, '[^a-z]+', ' ', 'g')) as words
        from locations
        where geom is not null
    ) p
    group by 1, 2
    having count(*) filter (where words ~ '^(ke )?(the )?(republic of )?(kenya|kenia)$') >= 3
       and count(*) filter (where words ~ '^(ke )?(the )?(republic of )?(kenya|kenia)$')
           >= 0.4 * count(*) filter (where words not in ('', 'ke'))
),
by_point as (
    select l.iati_identifier, l.location_number, c.county_code
    from locations l
    join {{ ref('stg_boundaries__counties') }} c on st_intersects(c.geom, l.geom)
    where not exists (
        select 1 from centre_points cp
        where cp.lat = round(l.latitude::numeric, 3) and cp.lon = round(l.longitude::numeric, 3)
    )
),
at_centre as (
    select l.iati_identifier, l.location_number
    from locations l
    join centre_points cp on cp.lat = round(l.latitude::numeric, 3) and cp.lon = round(l.longitude::numeric, 3)
),
by_alias as (
    select l.iati_identifier, l.location_number, a.county_code
    from locations l
    join {{ ref('county_aliases') }} a on trim(regexp_replace(l.name_clean, '\s+county$', '')) = a.alias
),
by_name as (
    select distinct on (l.iati_identifier, l.location_number) l.iati_identifier, l.location_number, c.county_code
    from locations l
    join {{ ref('counties') }} c
      on l.name_clean ~ ('(^|[^a-z])' || lower(replace(c.county_name, '-', '[- ]')) || '([^a-z]|$)')
    order by l.iati_identifier, l.location_number, length(c.county_name) desc
)
select
    l.iati_identifier,
    l.location_number,
    l.location_name,
    l.latitude,
    l.longitude,
    l.location_reach,
    l.location_class,
    coalesce(p.county_code, a.county_code, n.county_code) as county_code,
    ac.iati_identifier is not null as at_country_centre,
    case
        when p.county_code is not null then 'Point'
        when a.county_code is not null or n.county_code is not null then 'Name'
        when ac.iati_identifier is not null then 'Kenya as a whole'
        when l.geom is not null then 'Point outside Kenya'
        when l.name_clean ~ '(^|[^a-z])kenya([^a-z]|$)' then 'Kenya as a whole'
        else 'Not placed'
    end as placed_by
from locations l
left join by_point p using (iati_identifier, location_number)
left join by_alias a using (iati_identifier, location_number)
left join by_name n using (iati_identifier, location_number)
left join at_centre ac using (iati_identifier, location_number)
