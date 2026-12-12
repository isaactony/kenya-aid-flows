-- Publishers registered with IATI, keyed by their organisation identifier.
select distinct on (organisation_identifier)
    publisher,
    organisation_identifier,
    name as publisher_name,
    organisation_type,
    hq_country,
    reporting_source_type
from {{ source('raw', 'iati_reporting_orgs') }}
order by organisation_identifier, publisher
