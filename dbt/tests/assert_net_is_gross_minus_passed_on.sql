select * from {{ ref('mart_spend_yearly') }} where abs(gross_usd - passed_on_usd - net_usd) > 0.01
