WITH pagos AS (
  SELECT txn_id, txn_ts, unix_timestamp(txn_ts) AS seg, payer_user_id, payee_vpa, payee_type,
         amount, device_id, status
  FROM {{ ref('transactions') }}
),
-- Comportamiento de quien paga. Las ventanas terminan 1 segundo antes del pago.
pagador AS (
  SELECT txn_id,
    count(*) OVER (PARTITION BY payer_user_id ORDER BY seg
                   RANGE BETWEEN 600 PRECEDING AND 1 PRECEDING) AS pagos_10m,
    avg(CASE WHEN status = 'SUCCESS' THEN amount END)
      OVER (PARTITION BY payer_user_id ORDER BY seg
            RANGE BETWEEN 2592000 PRECEDING AND 1 PRECEDING) AS monto_habitual,
    count(*) OVER (PARTITION BY payer_user_id, payee_vpa ORDER BY seg
                   RANGE BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS pagos_previos_al_receptor
  FROM pagos
),
-- Personas distintas que le pagaron a este receptor en los 7 días anteriores.
receptor AS (
  SELECT txn_id,
    size(collect_set(CASE WHEN status = 'SUCCESS' THEN payer_user_id END)
      OVER (PARTITION BY payee_vpa ORDER BY seg
            RANGE BETWEEN 604800 PRECEDING AND 1 PRECEDING)) AS remitentes_7d
  FROM pagos WHERE payee_type = 'P2P'
),
-- Un teléfono es "compartido" desde que lo usa su tercer cliente, no antes.
primer_uso AS (
  SELECT device_id, payer_user_id, min(txn_ts) AS desde FROM pagos GROUP BY device_id, payer_user_id
),
telefono_compartido AS (
  SELECT device_id, desde AS compartido_desde
  FROM (SELECT *, row_number() OVER (PARTITION BY device_id ORDER BY desde, payer_user_id) AS n
        FROM primer_uso)
  WHERE n = 3
),
cliente_compartido AS (
  SELECT payer_user_id AS user_id, min(greatest(desde, compartido_desde)) AS marcado_desde
  FROM primer_uso JOIN telefono_compartido USING (device_id)
  GROUP BY payer_user_id
),
-- Quejas de fraude contra el receptor que ya existían en el momento del pago.
quejas AS (
  SELECT t.payee_vpa, c.complaint_id, c.raised_at
  FROM {{ ref('complaints_ai') }} c JOIN pagos t USING (txn_id)
  WHERE c.ai_category IN ('account_takeover', 'phishing')
),
quejas_previas AS (
  SELECT p.txn_id, count(DISTINCT q.complaint_id) AS n
  FROM pagos p JOIN quejas q ON q.payee_vpa = p.payee_vpa AND q.raised_at < p.txn_ts
  GROUP BY p.txn_id
)
SELECT
  p.txn_id, p.txn_ts, p.payer_user_id, p.payee_vpa, p.amount, p.status,
  round(ln(1 + p.amount), 3)                                                    AS amount_log,
  CAST(round(least(p.amount / coalesce(g.monto_habitual, p.amount), 50), 2) AS DOUBLE) AS times_usual_amount,
  CAST(g.pagos_10m AS INT)                                                      AS payments_last_10m,
  CAST(g.pagos_previos_al_receptor = 0 AS INT)                                  AS is_new_payee,
  CAST(coalesce(p.txn_ts < d.first_seen_at + INTERVAL 24 HOURS, true) AS INT)   AS is_new_phone,
  CAST(coalesce(d.user_id <> p.payer_user_id, false) AS INT)                    AS is_someone_elses_phone,
  CAST(hour(from_utc_timestamp(p.txn_ts, 'Asia/Kolkata')) < 5 AS INT)           AS is_night,
  CAST(p.payee_type = 'P2P' AS INT)                                             AS is_to_person,
  coalesce(r.remitentes_7d, 0)                                                  AS receiver_senders_7d,
  -- Los comercios no son clientes, así que no tienen antigüedad: reciben el tope de 365.
  coalesce(greatest(least(datediff(p.txn_ts, u.signup_ts), 365), 0), 365)       AS receiver_account_age_days,
  CAST(coalesce(s.marcado_desde < p.txn_ts, false) AS INT)                      AS receiver_on_shared_phone,
  CAST(coalesce(q.n, 0) AS INT)                                                 AS receiver_fraud_complaints
FROM pagos p
JOIN pagador g USING (txn_id)
LEFT JOIN receptor r USING (txn_id)
LEFT JOIN quejas_previas q USING (txn_id)
LEFT JOIN {{ ref('devices') }} d ON d.device_id = p.device_id
LEFT JOIN {{ ref('users') }} u ON u.upi_id = p.payee_vpa
LEFT JOIN cliente_compartido s ON s.user_id = u.user_id
