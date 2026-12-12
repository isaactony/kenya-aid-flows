-- The counties each activity names through its locations. An activity's money is shared equally between
-- them, because IATI gives no way to say how much goes to each place.
select
    iati_identifier,
    county_code,
    1.0 / count(*) over (partition by iati_identifier) as county_share
from (select distinct iati_identifier, county_code from {{ ref('int_location_counties') }} where county_code is not null) d
