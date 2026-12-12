-- An activity's money is split across the counties it names, so its county shares must add up to one.
select iati_identifier, sum(county_share) as total
from {{ ref('int_activity_counties') }}
group by 1
having abs(sum(county_share) - 1) > 1e-9
