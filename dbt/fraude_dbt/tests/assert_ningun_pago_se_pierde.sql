-- Todo pago de Bronze debe estar en Silver o en cuarentena. Devuelve los que faltan.
select txn_id from {{ source('bronze', 'transactions_changes') }} where txn_id is not null
except
(select txn_id from {{ ref('transactions') }} union all select txn_id from {{ ref('transactions_quarantine') }})
