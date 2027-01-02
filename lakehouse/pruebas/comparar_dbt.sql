-- Compara fila por fila las tablas oficiales (dbt) con las del pipeline de referencia.
-- solo_pipeline y solo_dbt deben ser 0 en todas. Solo es válida si los dos procesaron el mismo Bronze.
WITH comparacion AS (
  SELECT 'gold.daily_summary' AS tabla,
         (SELECT count(*) FROM workspace.atliq_gold.daily_summary) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_gold.daily_summary) AS dbt,
         (SELECT count(*) FROM (SELECT day, payments, payment_value_inr, payments_declined, money_stopped_inr, fraud_payments, fraud_value_inr, fraud_value_stopped_inr, face_checks_asked, guard_p95_ms, complaints, phishing_complaints, account_takeover_complaints, payments_quarantined FROM workspace.atliq_gold.daily_summary EXCEPT ALL SELECT day, payments, payment_value_inr, payments_declined, money_stopped_inr, fraud_payments, fraud_value_inr, fraud_value_stopped_inr, face_checks_asked, guard_p95_ms, complaints, phishing_complaints, account_takeover_complaints, payments_quarantined FROM workspace.atliq_dbt_gold.daily_summary)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT day, payments, payment_value_inr, payments_declined, money_stopped_inr, fraud_payments, fraud_value_inr, fraud_value_stopped_inr, face_checks_asked, guard_p95_ms, complaints, phishing_complaints, account_takeover_complaints, payments_quarantined FROM workspace.atliq_dbt_gold.daily_summary EXCEPT ALL SELECT day, payments, payment_value_inr, payments_declined, money_stopped_inr, fraud_payments, fraud_value_inr, fraud_value_stopped_inr, face_checks_asked, guard_p95_ms, complaints, phishing_complaints, account_takeover_complaints, payments_quarantined FROM workspace.atliq_gold.daily_summary)) AS solo_dbt
  UNION ALL SELECT 'gold.fraud_labels' AS tabla,
         (SELECT count(*) FROM workspace.atliq_gold.fraud_labels) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_gold.fraud_labels) AS dbt,
         (SELECT count(*) FROM (SELECT txn_id, is_fraud, label_source FROM workspace.atliq_gold.fraud_labels EXCEPT ALL SELECT txn_id, is_fraud, label_source FROM workspace.atliq_dbt_gold.fraud_labels)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT txn_id, is_fraud, label_source FROM workspace.atliq_dbt_gold.fraud_labels EXCEPT ALL SELECT txn_id, is_fraud, label_source FROM workspace.atliq_gold.fraud_labels)) AS solo_dbt
  UNION ALL SELECT 'gold.payment_features' AS tabla,
         (SELECT count(*) FROM workspace.atliq_gold.payment_features) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_gold.payment_features) AS dbt,
         (SELECT count(*) FROM (SELECT txn_id, txn_ts, payer_user_id, payee_vpa, amount, status, amount_log, times_usual_amount, payments_last_10m, is_new_payee, is_new_phone, is_someone_elses_phone, is_night, is_to_person, receiver_senders_7d, receiver_account_age_days, receiver_on_shared_phone, receiver_fraud_complaints FROM workspace.atliq_gold.payment_features EXCEPT ALL SELECT txn_id, txn_ts, payer_user_id, payee_vpa, amount, status, amount_log, times_usual_amount, payments_last_10m, is_new_payee, is_new_phone, is_someone_elses_phone, is_night, is_to_person, receiver_senders_7d, receiver_account_age_days, receiver_on_shared_phone, receiver_fraud_complaints FROM workspace.atliq_dbt_gold.payment_features)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT txn_id, txn_ts, payer_user_id, payee_vpa, amount, status, amount_log, times_usual_amount, payments_last_10m, is_new_payee, is_new_phone, is_someone_elses_phone, is_night, is_to_person, receiver_senders_7d, receiver_account_age_days, receiver_on_shared_phone, receiver_fraud_complaints FROM workspace.atliq_dbt_gold.payment_features EXCEPT ALL SELECT txn_id, txn_ts, payer_user_id, payee_vpa, amount, status, amount_log, times_usual_amount, payments_last_10m, is_new_payee, is_new_phone, is_someone_elses_phone, is_night, is_to_person, receiver_senders_7d, receiver_account_age_days, receiver_on_shared_phone, receiver_fraud_complaints FROM workspace.atliq_gold.payment_features)) AS solo_dbt
  UNION ALL SELECT 'gold.receiver_profile' AS tabla,
         (SELECT count(*) FROM workspace.atliq_gold.receiver_profile) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_gold.receiver_profile) AS dbt,
         (SELECT count(*) FROM (SELECT payee_vpa, user_id, full_name, account_age_days, senders_7d, received_7d, on_shared_phone, fraud_complaints, as_of FROM workspace.atliq_gold.receiver_profile EXCEPT ALL SELECT payee_vpa, user_id, full_name, account_age_days, senders_7d, received_7d, on_shared_phone, fraud_complaints, as_of FROM workspace.atliq_dbt_gold.receiver_profile)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT payee_vpa, user_id, full_name, account_age_days, senders_7d, received_7d, on_shared_phone, fraud_complaints, as_of FROM workspace.atliq_dbt_gold.receiver_profile EXCEPT ALL SELECT payee_vpa, user_id, full_name, account_age_days, senders_7d, received_7d, on_shared_phone, fraud_complaints, as_of FROM workspace.atliq_gold.receiver_profile)) AS solo_dbt
  UNION ALL SELECT 'silver.case_reviews' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.case_reviews) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.case_reviews) AS dbt,
         (SELECT count(*) FROM (SELECT txn_id, verdict, reviewed_at, created_at, updated_at FROM workspace.atliq_silver.case_reviews EXCEPT ALL SELECT txn_id, verdict, reviewed_at, created_at, updated_at FROM workspace.atliq_dbt_silver.case_reviews)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT txn_id, verdict, reviewed_at, created_at, updated_at FROM workspace.atliq_dbt_silver.case_reviews EXCEPT ALL SELECT txn_id, verdict, reviewed_at, created_at, updated_at FROM workspace.atliq_silver.case_reviews)) AS solo_dbt
  UNION ALL SELECT 'silver.complaints_ai' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.complaints_ai) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.complaints_ai) AS dbt,
         (SELECT count(*) FROM (SELECT complaint_id, txn_id, user_id, raised_at, channel, message, ai_category, ai_error FROM workspace.atliq_silver.complaints_ai EXCEPT ALL SELECT complaint_id, txn_id, user_id, raised_at, channel, message, ai_category, ai_error FROM workspace.atliq_dbt_silver.complaints_ai)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT complaint_id, txn_id, user_id, raised_at, channel, message, ai_category, ai_error FROM workspace.atliq_dbt_silver.complaints_ai EXCEPT ALL SELECT complaint_id, txn_id, user_id, raised_at, channel, message, ai_category, ai_error FROM workspace.atliq_silver.complaints_ai)) AS solo_dbt
  UNION ALL SELECT 'silver.devices' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.devices) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.devices) AS dbt,
         (SELECT count(*) FROM (SELECT device_id, user_id, device_model, first_seen_at, last_seen_at, created_at, updated_at FROM workspace.atliq_silver.devices EXCEPT ALL SELECT device_id, user_id, device_model, first_seen_at, last_seen_at, created_at, updated_at FROM workspace.atliq_dbt_silver.devices)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT device_id, user_id, device_model, first_seen_at, last_seen_at, created_at, updated_at FROM workspace.atliq_dbt_silver.devices EXCEPT ALL SELECT device_id, user_id, device_model, first_seen_at, last_seen_at, created_at, updated_at FROM workspace.atliq_silver.devices)) AS solo_dbt
  UNION ALL SELECT 'silver.fraud_truth' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.fraud_truth) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.fraud_truth) AS dbt,
         (SELECT count(*) FROM (SELECT txn_id, pattern, incident_id, created_at, updated_at FROM workspace.atliq_silver.fraud_truth EXCEPT ALL SELECT txn_id, pattern, incident_id, created_at, updated_at FROM workspace.atliq_dbt_silver.fraud_truth)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT txn_id, pattern, incident_id, created_at, updated_at FROM workspace.atliq_dbt_silver.fraud_truth EXCEPT ALL SELECT txn_id, pattern, incident_id, created_at, updated_at FROM workspace.atliq_silver.fraud_truth)) AS solo_dbt
  UNION ALL SELECT 'silver.payment_decisions' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.payment_decisions) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.payment_decisions) AS dbt,
         (SELECT count(*) FROM (SELECT decision_id, decided_at, user_id, payee_vpa, amount, device_id, decision, reasons, latency_ms, txn_id, created_at, updated_at FROM workspace.atliq_silver.payment_decisions EXCEPT ALL SELECT decision_id, decided_at, user_id, payee_vpa, amount, device_id, decision, reasons, latency_ms, txn_id, created_at, updated_at FROM workspace.atliq_dbt_silver.payment_decisions)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT decision_id, decided_at, user_id, payee_vpa, amount, device_id, decision, reasons, latency_ms, txn_id, created_at, updated_at FROM workspace.atliq_dbt_silver.payment_decisions EXCEPT ALL SELECT decision_id, decided_at, user_id, payee_vpa, amount, device_id, decision, reasons, latency_ms, txn_id, created_at, updated_at FROM workspace.atliq_silver.payment_decisions)) AS solo_dbt
  UNION ALL SELECT 'silver.transactions' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.transactions) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.transactions) AS dbt,
         (SELECT count(*) FROM (SELECT txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name, amount, device_id, city, status, created_at, updated_at FROM workspace.atliq_silver.transactions EXCEPT ALL SELECT txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name, amount, device_id, city, status, created_at, updated_at FROM workspace.atliq_dbt_silver.transactions)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name, amount, device_id, city, status, created_at, updated_at FROM workspace.atliq_dbt_silver.transactions EXCEPT ALL SELECT txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name, amount, device_id, city, status, created_at, updated_at FROM workspace.atliq_silver.transactions)) AS solo_dbt
  UNION ALL SELECT 'silver.transactions_quarantine' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.transactions_quarantine) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.transactions_quarantine) AS dbt,
         (SELECT count(*) FROM (SELECT txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name, amount, device_id, city, status, created_at, updated_at, reglas_rotas FROM workspace.atliq_silver.transactions_quarantine EXCEPT ALL SELECT txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name, amount, device_id, city, status, created_at, updated_at, reglas_rotas FROM workspace.atliq_dbt_silver.transactions_quarantine)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name, amount, device_id, city, status, created_at, updated_at, reglas_rotas FROM workspace.atliq_dbt_silver.transactions_quarantine EXCEPT ALL SELECT txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, payee_name, amount, device_id, city, status, created_at, updated_at, reglas_rotas FROM workspace.atliq_silver.transactions_quarantine)) AS solo_dbt
  UNION ALL SELECT 'silver.users' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.users) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.users) AS dbt,
         (SELECT count(*) FROM (SELECT user_id, full_name, phone, email, upi_id, city, kyc_level, status, signup_ts, created_at, updated_at FROM workspace.atliq_silver.users EXCEPT ALL SELECT user_id, full_name, phone, email, upi_id, city, kyc_level, status, signup_ts, created_at, updated_at FROM workspace.atliq_dbt_silver.users)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT user_id, full_name, phone, email, upi_id, city, kyc_level, status, signup_ts, created_at, updated_at FROM workspace.atliq_dbt_silver.users EXCEPT ALL SELECT user_id, full_name, phone, email, upi_id, city, kyc_level, status, signup_ts, created_at, updated_at FROM workspace.atliq_silver.users)) AS solo_dbt
  UNION ALL SELECT 'silver.users_history' AS tabla,
         (SELECT count(*) FROM workspace.atliq_silver.users_history) AS pipeline,
         (SELECT count(*) FROM workspace.atliq_dbt_silver.users_history) AS dbt,
         (SELECT count(*) FROM (SELECT user_id, full_name, phone, email, upi_id, city, kyc_level, status, signup_ts, created_at, updated_at, __START_AT, __END_AT FROM workspace.atliq_silver.users_history EXCEPT ALL SELECT user_id, full_name, phone, email, upi_id, city, kyc_level, status, signup_ts, created_at, updated_at, __START_AT, __END_AT FROM workspace.atliq_dbt_silver.users_history)) AS solo_pipeline,
         (SELECT count(*) FROM (SELECT user_id, full_name, phone, email, upi_id, city, kyc_level, status, signup_ts, created_at, updated_at, __START_AT, __END_AT FROM workspace.atliq_dbt_silver.users_history EXCEPT ALL SELECT user_id, full_name, phone, email, upi_id, city, kyc_level, status, signup_ts, created_at, updated_at, __START_AT, __END_AT FROM workspace.atliq_silver.users_history)) AS solo_dbt
)
SELECT *, solo_pipeline = 0 AND solo_dbt = 0 AS iguales FROM comparacion ORDER BY tabla;
