-- append y no merge: se guarda cada versión rechazada, y txn_id puede venir vacío.
{{ config(incremental_strategy='append') }}

select *
from {{ ref('stg_pagos') }}
where size(reglas_rotas) > 0
  and {{ solo_nuevos() }}
