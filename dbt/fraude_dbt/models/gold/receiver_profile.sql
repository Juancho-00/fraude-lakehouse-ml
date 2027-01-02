-- 'Ahora' es el último pago cargado: los datos son simulados y no avanzan con el reloj.
WITH corte AS (SELECT max(txn_ts) AS as_of FROM {{ ref('transactions') }}),
recibido AS (
  SELECT payee_vpa, count(DISTINCT payer_user_id) AS senders_7d, sum(amount) AS received_7d
  FROM {{ ref('transactions') }} CROSS JOIN corte
  WHERE payee_type = 'P2P' AND status = 'SUCCESS' AND txn_ts > as_of - INTERVAL 7 DAYS
  GROUP BY payee_vpa
),
telefono_compartido AS (
  SELECT device_id FROM {{ ref('transactions') }}
  GROUP BY device_id HAVING count(DISTINCT payer_user_id) >= 3
),
cliente_compartido AS (
  SELECT DISTINCT payer_user_id AS user_id
  FROM {{ ref('transactions') }} JOIN telefono_compartido USING (device_id)
),
quejas AS (
  SELECT t.payee_vpa, count(DISTINCT c.complaint_id) AS fraud_complaints
  FROM {{ ref('complaints_ai') }} c JOIN {{ ref('transactions') }} t USING (txn_id)
  WHERE c.ai_category IN ('account_takeover', 'phishing')
  GROUP BY t.payee_vpa
)
SELECT u.upi_id AS payee_vpa, u.user_id, u.full_name,
       greatest(datediff(corte.as_of, u.signup_ts), 0) AS account_age_days,
       coalesce(r.senders_7d, 0)       AS senders_7d,
       coalesce(r.received_7d, 0)      AS received_7d,
       s.user_id IS NOT NULL           AS on_shared_phone,
       coalesce(q.fraud_complaints, 0) AS fraud_complaints,
       corte.as_of
FROM {{ ref('users') }} u CROSS JOIN corte
LEFT JOIN recibido r ON r.payee_vpa = u.upi_id
LEFT JOIN cliente_compartido s ON s.user_id = u.user_id
LEFT JOIN quejas q ON q.payee_vpa = u.upi_id
