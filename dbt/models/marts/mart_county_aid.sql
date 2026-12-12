-- Net spending that publishers place in a named county, per person and per poor person, next to each
-- county's poverty, distance to health care and recent failed rainy seasons.
with placed as (
    select
        c.county_code,
        sum(y.net_usd * c.county_share) as placed_usd,
        sum(y.net_usd * c.county_share) filter (where y.finance_group = 'Grant') as placed_grant_usd,
        sum(y.net_usd * c.county_share) filter (where y.finance_group = 'Loan') as placed_loan_usd,
        count(distinct y.iati_identifier) as activities,
        count(distinct y.reporting_org_ref) as publishers
    from {{ ref('mart_spend_yearly') }} y
    join {{ ref('int_activity_counties') }} c using (iati_identifier)
    group by 1
),
seasons as (
    select county_code, count(*) filter (where is_poor) as poor_seasons
    from {{ ref('stg_portfolio__county_seasons') }}
    where year between {{ var('first_year') }} and {{ var('last_year') }}
    group by 1
)
select
    k.county_code,
    k.county_name,
    pop.population,
    m.poor_share,
    m.mpi,
    round(pop.population * m.poor_share) as poor_people,
    coalesce(p.placed_usd, 0) as placed_usd,
    coalesce(p.placed_grant_usd, 0) as placed_grant_usd,
    coalesce(p.placed_loan_usd, 0) as placed_loan_usd,
    coalesce(p.placed_usd, 0) / pop.population as usd_per_person,
    coalesce(p.placed_grant_usd, 0) / pop.population as grant_usd_per_person,
    coalesce(p.placed_grant_usd, 0) / nullif(pop.population * m.poor_share, 0) as grant_usd_per_poor_person,
    coalesce(p.activities, 0) as activities,
    coalesce(p.publishers, 0) as publishers,
    h.share_over_5km_facility,
    h.share_over_20km_hospital,
    s.poor_seasons,
    rank() over (order by m.poor_share desc) as poverty_rank
from {{ ref('counties') }} k
join {{ ref('stg_boundaries__counties') }} b using (county_code)
join {{ ref('stg_knbs__population') }} pop on pop.pcode = b.source_code
join {{ ref('stg_ophi__mpi') }} m on m.pcode = b.source_code
left join placed p using (county_code)
left join {{ ref('stg_portfolio__health_access') }} h using (county_code)
left join seasons s using (county_code)
