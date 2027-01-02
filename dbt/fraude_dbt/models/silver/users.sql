{{ config(materialized='view') }}

select * except (__START_AT, __END_AT)
from {{ ref('users_history') }}
where __END_AT is null
