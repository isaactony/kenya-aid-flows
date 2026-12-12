-- Every problem found in the IATI data for Kenya, one row per case, with the activity and an example.
with acts as (select * from {{ ref('stg_iati__activities') }}),
tx as (select * from {{ ref('int_transactions_usd') }}),
pubs as (select reporting_org_ref, publisher_name from {{ ref('int_publishers') }})

select 'Activity XML is not well formed' as issue, 'IATI' as source, r.dataset as publisher, null as iati_identifier,
       'activity ' || r.position || ' in ' || r.dataset as detail
from {{ source('raw', 'iati_activities') }} r
where not xml_is_well_formed_document(r.activity_xml)

union all
select 'Kenya given as a point at the centre of the country', 'IATI', p.publisher_name, l.iati_identifier,
       round(l.latitude::numeric, 2) || ', ' || round(l.longitude::numeric, 2) || coalesce(' named "' || left(nullif(trim(l.location_name), ''), 30) || '"', ' with no name')
from {{ ref('int_location_counties') }} l join acts a using (iati_identifier) left join pubs p using (reporting_org_ref)
where l.at_country_centre

union all
select 'Same activity published more than once', 'IATI', p.publisher_name, a.iati_identifier,
       a.copies || ' copies, kept the one in ' || a.dataset
from acts a left join pubs p using (reporting_org_ref)
where a.copies > 1

union all
select 'Transaction type is not an IATI code', 'IATI', p.publisher_name, t.iati_identifier,
       'type "' || coalesce(t.transaction_type, '') || '" on transaction ' || t.transaction_number
from tx t join acts a using (iati_identifier) left join pubs p using (reporting_org_ref)
where t.transaction_type is null or t.transaction_type !~ '^\d{1,2}$'

union all
select 'Transaction value is not a number', 'IATI', p.publisher_name, t.iati_identifier,
       '"' || coalesce(t.value_text, '') || '" on transaction ' || t.transaction_number
from tx t join acts a using (iati_identifier) left join pubs p using (reporting_org_ref)
where t.value is null

union all
select 'Spending in a currency with no exchange rate', 'IATI', p.publisher_name, t.iati_identifier,
       t.currency || ' ' || t.value || ' in ' || t.year
from tx t join acts a using (iati_identifier) left join pubs p using (reporting_org_ref)
where t.transaction_type in ('3', '4') and t.year between {{ var('first_year') }} and {{ var('last_year') }}
  and t.value is not null and t.lcu_per_usd is null

union all
select 'Spending dated in the future', 'IATI', p.publisher_name, t.iati_identifier,
       'transaction ' || t.transaction_number || ' dated ' || t.transaction_date
from tx t join acts a using (iati_identifier) left join pubs p using (reporting_org_ref)
where t.transaction_type in ('3', '4') and t.transaction_date > (select max(last_updated) from acts)

union all
select 'Kenya named with other countries but no percentage', 'IATI', p.publisher_name, a.iati_identifier,
       a.n_countries || ' countries and ' || a.n_regions || ' regions, split equally'
from acts a join {{ ref('int_activity_kenya_share') }} k using (iati_identifier) left join pubs p using (reporting_org_ref)
where k.kenya_share_method = 'Split equally, no percentage'

union all
select 'Sector percentages do not add up to 100', 'IATI', p.publisher_name, s.iati_identifier,
       'vocabulary ' || s.vocabulary || ' adds up to ' || round(sum(s.percentage), 2)
from {{ ref('stg_iati__sectors') }} s join acts a using (iati_identifier) left join pubs p using (reporting_org_ref)
where s.percentage is not null
group by p.publisher_name, s.iati_identifier, s.vocabulary
having abs(sum(s.percentage) - 100) > 0.5

union all
select 'Location point has latitude and longitude swapped', 'IATI', p.publisher_name, l.iati_identifier,
       coalesce(l.location_name, 'unnamed') || ' at ' || l.latitude || ', ' || l.longitude
from {{ ref('int_location_counties') }} l join acts a using (iati_identifier) left join pubs p using (reporting_org_ref)
cross join (select st_union(geom) as kenya from {{ ref('stg_boundaries__counties') }}) k
where l.placed_by = 'Point outside Kenya'
  and st_intersects(k.kenya, st_setsrid(st_makepoint(l.latitude::float, l.longitude::float), 4326))

union all
select 'Names escaped twice in the source', 'IATI', p.publisher_name, a.iati_identifier, left(r.title, 120)
from acts a left join pubs p using (reporting_org_ref)
join lateral (select (xpath('normalize-space(title[1])', a.activity_xml))[1]::text as title) r on true
where r.title like '%&amp;amp;%' or r.title like '%&amp;#%'

union all
select 'Disbursement to another IATI publisher without naming its activity', 'IATI', pf.publisher_name, s.iati_identifier,
       'to ' || coalesce(pt.publisher_name, s.receiving_publisher_ref) || ', ' || round(s.kenya_usd) || ' USD in ' || s.year
from {{ ref('int_spend_transactions') }} s
left join pubs pf on pf.reporting_org_ref = s.reporting_org_ref
left join pubs pt on pt.reporting_org_ref = s.receiving_publisher_ref
where s.passed_on_to = 'To another publisher, no activity named' and round(s.kenya_usd) <> 0
