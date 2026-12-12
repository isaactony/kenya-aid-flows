select
    county_code::int as county_code,
    share_over_5km::numeric as share_over_5km_facility,
    share_over_20km_hospital::numeric as share_over_20km_hospital
from {{ source('raw', 'portfolio_health_access') }}
