-- Un pago inválido nunca debe estar en Silver. Revisa el resultado, sin usar la macro de reglas.
select txn_id from {{ ref('transactions') }}
where amount is null or amount <= 0 or txn_ts > created_at + interval 10 minutes
