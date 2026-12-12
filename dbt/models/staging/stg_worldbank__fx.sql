select
    country,
    country_name,
    year::int as year,
    value::numeric as lcu_per_usd
from {{ source('raw', 'worldbank_fx') }}
where value is not null
