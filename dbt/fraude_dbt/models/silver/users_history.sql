-- Modelo y no snapshot: un snapshot solo ve el estado al momento de correr. Bronze ya tiene
-- todas las versiones, así que la historia se reconstruye completa y se puede rehacer.
{{ config(materialized='table') }}

with cambios as (
    select
        * except (_ingested_at, _batch),
        -- Solo estos cambios abren una versión nueva. Son los que importan en un robo de cuenta.
        struct(email, phone, upi_id, city, kyc_level, status) as vigilado
    from {{ source('bronze', 'users_changes') }}
),

marcados as (
    select
        *,
        case
            when row_number() over (partition by user_id order by updated_at) = 1 then 1
            when vigilado is distinct from lag(vigilado) over (partition by user_id order by updated_at) then 1
            else 0
        end as abre_version
    from cambios
),

numerados as (
    select *, sum(abre_version) over (partition by user_id order by updated_at) as n_version
    from marcados
),

versiones as (
    select
        * except (vigilado, abre_version),
        min(updated_at) over (partition by user_id, n_version) as __START_AT
    from numerados
    qualify row_number() over (partition by user_id, n_version order by updated_at desc) = 1
)

select
    * except (n_version),
    lead(__START_AT) over (partition by user_id order by __START_AT) as __END_AT
from versiones
