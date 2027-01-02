{{ config(materialized='ephemeral') }}

with normalizados as (
    select * except (status), upper(trim(status)) as status
    from {{ source('bronze', 'transactions_changes') }}
)

select *, {{ reglas_rotas() }} as reglas_rotas
from normalizados
