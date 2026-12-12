{{ config(materialized='table') }}

-- Activity-level sectors. Vocabulary 1 (the default) is the OECD DAC five-digit purpose code and
-- vocabulary 2 the three-digit DAC category. Other vocabularies are kept but not used for the sector split.
select
    a.iati_identifier,
    f.sector_number::int as sector_number,
    nullif(trim(f.code), '') as sector_code,
    coalesce(nullif(trim(f.vocabulary), ''), '1') as vocabulary,
    case when f.percentage_text ~ '^\s*\d+(\.\d+)?\s*$' then trim(f.percentage_text)::numeric end as percentage
from {{ ref('stg_iati__activities') }} a,
xmltable('/iati-activity/sector' passing a.activity_xml columns
    sector_number    for ordinality,
    code             text path '@code',
    vocabulary       text path '@vocabulary',
    percentage_text  text path '@percentage'
) f
