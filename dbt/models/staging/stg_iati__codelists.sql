select codelist, code, name, category, status from {{ source('raw', 'iati_codelists') }}
