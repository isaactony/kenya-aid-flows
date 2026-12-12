select
    county_code::int as county_code,
    year::int as year,
    season,
    share_of_normal::numeric as share_of_normal,
    is_poor::boolean as is_poor
from {{ source('raw', 'portfolio_county_seasons') }}
