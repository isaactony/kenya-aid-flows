select iati_identifier, sum(share) as total
from {{ ref('int_activity_sector_shares') }}
group by 1
having abs(sum(share) - 1) > 1e-6
