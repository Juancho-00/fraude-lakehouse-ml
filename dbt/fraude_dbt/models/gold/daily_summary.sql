WITH pagos AS (
  SELECT to_date(from_utc_timestamp(t.txn_ts, 'Asia/Kolkata')) AS day, t.amount, t.status, f.txn_id IS NOT NULL AS es_fraude,
         -- Detenido por Fraud Guard: rechazado, o no pasó la verificación adicional.
         -- Un FAILED sin decisión es una falla técnica y no cuenta como ahorro.
         t.status = 'DECLINED' OR (t.status = 'FAILED' AND v.txn_id IS NOT NULL) AS detenido
  FROM {{ ref('transactions') }} t
  LEFT JOIN {{ ref('fraud_truth') }} f USING (txn_id)
  LEFT JOIN (SELECT DISTINCT txn_id FROM {{ ref('payment_decisions') }} WHERE decision = 'STEP_UP') v USING (txn_id)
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
  SELECT to_date(from_utc_timestamp(decided_at, 'Asia/Kolkata')) AS day, count_if(decision = 'STEP_UP') AS face_checks_asked,
         round(percentile(latency_ms, 0.95), 2) AS guard_p95_ms
  FROM {{ ref('payment_decisions') }} GROUP BY 1
),
quejas AS (
  SELECT to_date(from_utc_timestamp(raised_at, 'Asia/Kolkata')) AS day, count(*) AS complaints,
         count_if(ai_category = 'phishing') AS phishing_complaints,
         count_if(ai_category = 'account_takeover') AS account_takeover_complaints
  FROM {{ ref('complaints_ai') }} GROUP BY 1
),
-- Por fecha de registro: la fecha del pago puede ser justo el dato malo.
cuarentena AS (
  SELECT to_date(from_utc_timestamp(created_at, 'Asia/Kolkata')) AS day, count(DISTINCT txn_id) AS payments_quarantined
  FROM {{ ref('transactions_quarantine') }} GROUP BY 1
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
