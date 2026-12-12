-- Splitting money across sectors and counties must not create or lose any of it.
with yearly as (select sum(net_usd) as usd from {{ ref('mart_spend_yearly') }}),
sectors as (select sum(net_usd) as usd from {{ ref('mart_sector_spend') }}),
counties as (
    select sum(y.net_usd) as usd
    from {{ ref('mart_spend_yearly') }} y
    where y.iati_identifier in (select iati_identifier from {{ ref('int_activity_counties') }})
),
placed as (select sum(placed_usd) as usd from {{ ref('mart_county_aid') }})
select * from yearly, sectors, counties, placed
where abs(yearly.usd - sectors.usd) > 1 or abs(counties.usd - placed.usd) > 1
