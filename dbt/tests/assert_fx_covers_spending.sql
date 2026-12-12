-- Almost all spending must convert to dollars. Fails if more than 0.5% of spending transactions in the
-- analysis years are in a currency and year with no exchange rate.
{{ config(severity='error') }}
select count(*) filter (where lcu_per_usd is null)::numeric / count(*) as share_unconverted
from {{ ref('int_transactions_usd') }}
where transaction_type in ('3', '4') and year between {{ var('first_year') }} and {{ var('last_year') }} and value is not null
having count(*) filter (where lcu_per_usd is null)::numeric / count(*) > 0.005
