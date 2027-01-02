"""Consultas de la capa Gold.

Regla principal de payment_features: cada variable usa solo lo que se sabía ANTES del pago.
Si una variable mira el futuro, el modelo saca notas excelentes en las pruebas y falla en producción.
"""


def payment_features(silver: str) -> str:
    """Una fila por pago válido, con las variables del modelo."""
    return f"""
WITH pagos AS (
  SELECT txn_id, txn_ts, unix_timestamp(txn_ts) AS seg, payer_user_id, payee_vpa, payee_type,
         amount, device_id, status
  FROM {silver}.transactions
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
  FROM {silver}.complaints_ai c JOIN pagos t USING (txn_id)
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
LEFT JOIN {silver}.devices d ON d.device_id = p.device_id
LEFT JOIN {silver}.users u ON u.upi_id = p.payee_vpa
LEFT JOIN cliente_compartido s ON s.user_id = u.user_id
"""


def receiver_profile(silver: str) -> str:
    """Una fila por cliente visto como receptor de dinero, con la foto más reciente.

    Sirve para consultar el riesgo actual de una cuenta, no para entrenar: los pagos viejos
    verían datos del futuro. 'Ahora' es el último pago cargado, porque los datos son simulados
    y no avanzan con el reloj.
    """
    return f"""
WITH corte AS (SELECT max(txn_ts) AS as_of FROM {silver}.transactions),
recibido AS (
  SELECT payee_vpa, count(DISTINCT payer_user_id) AS senders_7d, sum(amount) AS received_7d
  FROM {silver}.transactions CROSS JOIN corte
  WHERE payee_type = 'P2P' AND status = 'SUCCESS' AND txn_ts > as_of - INTERVAL 7 DAYS
  GROUP BY payee_vpa
),
telefono_compartido AS (
  SELECT device_id FROM {silver}.transactions
  GROUP BY device_id HAVING count(DISTINCT payer_user_id) >= 3
),
cliente_compartido AS (
  SELECT DISTINCT payer_user_id AS user_id
  FROM {silver}.transactions JOIN telefono_compartido USING (device_id)
),
quejas AS (
  SELECT t.payee_vpa, count(DISTINCT c.complaint_id) AS fraud_complaints
  FROM {silver}.complaints_ai c JOIN {silver}.transactions t USING (txn_id)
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
FROM {silver}.users u CROSS JOIN corte
LEFT JOIN recibido r ON r.payee_vpa = u.upi_id
LEFT JOIN cliente_compartido s ON s.user_id = u.user_id
LEFT JOIN quejas q ON q.payee_vpa = u.upi_id
"""


def fraud_labels(silver: str) -> str:
    """La respuesta que aprende el modelo. El veredicto de un analista manda sobre todo lo demás."""
    return f"""
SELECT t.txn_id,
  CASE WHEN r.verdict = 'fraud' THEN 1
       WHEN r.verdict = 'genuine' THEN 0
       WHEN f.txn_id IS NOT NULL THEN 1
       ELSE 0 END AS is_fraud,
  CASE WHEN r.verdict IS NOT NULL THEN 'analyst'
       WHEN f.txn_id IS NOT NULL THEN 'answer_key'
       ELSE 'none' END AS label_source
FROM {silver}.transactions t
LEFT JOIN {silver}.case_reviews r USING (txn_id)
LEFT JOIN {silver}.fraud_truth f USING (txn_id)
"""


def daily_summary(silver: str) -> str:
    """Una fila por día (hora de India) para Genie y la app. Montos en rupias (INR)."""
    dia = "to_date(from_utc_timestamp({}, 'Asia/Kolkata'))".format
    return f"""
WITH pagos AS (
  SELECT {dia('t.txn_ts')} AS day, t.amount, t.status, f.txn_id IS NOT NULL AS es_fraude,
         -- Detenido por Fraud Guard: rechazado, o no pasó la verificación adicional.
         -- Un FAILED sin decisión es una falla técnica y no cuenta como ahorro.
         t.status = 'DECLINED' OR (t.status = 'FAILED' AND v.txn_id IS NOT NULL) AS detenido
  FROM {silver}.transactions t
  LEFT JOIN {silver}.fraud_truth f USING (txn_id)
  LEFT JOIN (SELECT DISTINCT txn_id FROM {silver}.payment_decisions WHERE decision = 'STEP_UP') v USING (txn_id)
),
por_dia AS (
  SELECT day, count(*) AS payments, sum(amount) AS payment_value_inr,
         count_if(status = 'DECLINED') AS payments_declined,
         coalesce(sum(amount) FILTER (WHERE detenido), 0) AS money_stopped_inr,
         count_if(es_fraude) AS fraud_payments,
         coalesce(sum(amount) FILTER (WHERE es_fraude), 0) AS fraud_value_inr,
         coalesce(sum(amount) FILTER (WHERE es_fraude AND detenido), 0) AS fraud_value_stopped_inr
  FROM pagos GROUP BY day
),
decisiones AS (
  SELECT {dia('decided_at')} AS day, count_if(decision = 'STEP_UP') AS face_checks_asked,
         round(percentile(latency_ms, 0.95), 2) AS guard_p95_ms
  FROM {silver}.payment_decisions GROUP BY 1
),
quejas AS (
  SELECT {dia('raised_at')} AS day, count(*) AS complaints,
         count_if(ai_category = 'phishing') AS phishing_complaints,
         count_if(ai_category = 'account_takeover') AS account_takeover_complaints
  FROM {silver}.complaints_ai GROUP BY 1
),
-- Por fecha de registro: la fecha del pago puede ser justo el dato malo.
cuarentena AS (
  SELECT {dia('created_at')} AS day, count(DISTINCT txn_id) AS payments_quarantined
  FROM {silver}.transactions_quarantine GROUP BY 1
)
SELECT p.*,
       coalesce(d.face_checks_asked, 0) AS face_checks_asked, d.guard_p95_ms,
       coalesce(q.complaints, 0) AS complaints,
       coalesce(q.phishing_complaints, 0) AS phishing_complaints,
       coalesce(q.account_takeover_complaints, 0) AS account_takeover_complaints,
       coalesce(c.payments_quarantined, 0) AS payments_quarantined
FROM por_dia p
LEFT JOIN decisiones d USING (day)
LEFT JOIN quejas q USING (day)
LEFT JOIN cuarentena c USING (day)
"""
