-- OPHI's Global MPI for Kenya's counties, from the 2022 Demographic and Health Survey. The headcount ratio
-- is the share of people who are multidimensionally poor. The national row has no admin 1 code.
select
    nullif(admin_1_pcode, '') as pcode,
    coalesce(nullif(admin_1_name, ''), 'Kenya') as area_name,
    mpi::numeric as mpi,
    headcount_ratio::numeric / 100 as poor_share,
    intensity_of_deprivation::numeric / 100 as intensity,
    vulnerable_to_poverty::numeric / 100 as vulnerable_share,
    in_severe_poverty::numeric / 100 as severe_poor_share,
    survey || ' ' || left(start_date, 4) as survey
from {{ source('raw', 'ophi_mpi') }}
