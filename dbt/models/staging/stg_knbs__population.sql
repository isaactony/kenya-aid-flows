-- 2019 census population by county.
select
    adm1_pcode as pcode,
    adm1_name as county_name,
    t_tl::int as population,
    f_tl::int as female,
    m_tl::int as male
from {{ source('raw', 'knbs_population') }}
where adm1_pcode is not null
