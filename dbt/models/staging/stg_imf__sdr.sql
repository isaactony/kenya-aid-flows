select year::int as year, sdr_per_usd::numeric as sdr_per_usd
from {{ source('raw', 'imf_sdr') }}
where sdr_per_usd is not null
