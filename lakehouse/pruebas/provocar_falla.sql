-- Se ejecuta en el SQL Editor de LAKEBASE (Postgres), no en Databricks SQL.
-- Crea un pago de -500 copiando los datos de un pago real. Después: CDC, dbt build y comprobar
-- que está en transactions_quarantine y no en transactions.
INSERT INTO transactions (txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name,
                          amount, device_id, city, status)
SELECT 'T_CALIDAD_NEGATIVO', now(), payer_user_id, payee_vpa, payee_type, payee_name,
       -500, device_id, city, 'SUCCESS'
FROM transactions
WHERE txn_id = 'T_CDC_NORMAL'
ON CONFLICT (txn_id) DO NOTHING;
