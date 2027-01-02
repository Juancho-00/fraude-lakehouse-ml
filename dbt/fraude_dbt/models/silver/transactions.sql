{{ config(unique_key='txn_id') }}

with validos as (
    select * except (reglas_rotas) from {{ ref('stg_pagos') }} where size(reglas_rotas) = 0
)

{{ version_vigente('validos', 'txn_id') }}
