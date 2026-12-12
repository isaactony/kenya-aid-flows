-- The share of an activity's money that is for Kenya, when the transaction itself doesn't say.
-- IATI asks publishers to give a percentage for each recipient country and region. When they don't,
-- the money is split equally across every country and region the activity names.
select
    iati_identifier,
    case
        when kenya_percentage is not null then least(kenya_percentage / 100, 1)
        when activity_has_kenya and n_countries = 1 and n_regions = 0 then 1
        when activity_has_kenya then 1.0 / (n_countries + n_regions)
    end as kenya_share,
    case
        when kenya_percentage is not null then 'Percentage given'
        when activity_has_kenya and n_countries = 1 and n_regions = 0 then 'Kenya only'
        when activity_has_kenya then 'Split equally, no percentage'
        else 'Kenya named only on transactions'
    end as kenya_share_method
from {{ ref('stg_iati__activities') }}
