select
    a.iati_identifier,
    count(distinct l.county_code) as n_counties,
    case
        when count(distinct l.county_code) > 0 then 'Named counties'
        when bool_or(l.placed_by = 'Kenya as a whole') then 'Kenya as a whole'
        when count(l.location_number) > 0 then 'Locations that are not in Kenya or could not be placed'
        else 'No location given'
    end as geography
from {{ ref('stg_iati__activities') }} a
left join {{ ref('int_location_counties') }} l using (iati_identifier)
group by 1
