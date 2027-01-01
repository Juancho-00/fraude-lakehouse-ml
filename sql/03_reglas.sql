CREATE SCHEMA IF NOT EXISTS serving;

CREATE OR REPLACE FUNCTION risk.evaluate_payment(
  p_user TEXT, p_amount NUMERIC, p_payee TEXT, p_device TEXT,
  p_at TIMESTAMPTZ DEFAULT now()
) RETURNS TABLE (decision TEXT, reasons TEXT[])
LANGUAGE plpgsql STABLE AS $$
DECLARE
  v_status TEXT;
  v_decision TEXT := 'APPROVE';
  v_reasons TEXT[] := ARRAY[]::TEXT[];
  r JSONB;
  v_cnt_10m INT;
  v_dev_first TIMESTAMPTZ;
  v_dev_owner TEXT;
  v_new_payee BOOLEAN;
  v_avg NUMERIC;
  v_hist INT;
  v_hour INT;
  v_to_person BOOLEAN;
  v_level TEXT;
  v_score INT;
BEGIN
  
  -- Usuario inexistente
  SELECT u.status INTO v_status FROM users u WHERE u.user_id = p_user;
  IF v_status IS NULL THEN
    RETURN QUERY SELECT 'DECLINE'::TEXT, ARRAY['La cuenta del cliente no existe']::TEXT[];
    RETURN;
  END IF;
  
  -- Cuenta congelada
  IF v_status = 'blocked' THEN
    RETURN QUERY SELECT 'DECLINE'::TEXT, ARRAY['La cuenta del cliente está congelada']::TEXT[];
    RETURN;
  END IF;

  -- Destinatario bloqueado
  IF EXISTS (SELECT 1 FROM risk.payee_blocklist b WHERE b.payee_vpa = p_payee) THEN
    RETURN QUERY SELECT 'DECLINE'::TEXT, ARRAY['El destinatario está en la lista de bloqueo']::TEXT[];
    RETURN;
  END IF;

  -- Riesgo del modelo (se salta si aún no existe o si un analista descartó la cuenta)
  IF to_regclass('serving.account_risk') IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM risk.account_reviews a WHERE a.payee_vpa = p_payee) THEN
    EXECUTE 'SELECT risk_level, risk_score FROM serving.account_risk WHERE payee_vpa = $1'
      INTO v_level, v_score USING p_payee;
    IF v_level = 'high' THEN
      RETURN QUERY SELECT 'DECLINE'::TEXT, ARRAY[format('El modelo marca al destinatario con riesgo alto (%s/100)', v_score)]::TEXT[];
      RETURN;
    ELSIF v_level = 'medium' THEN
      v_decision := 'STEP_UP';
      v_reasons := v_reasons || format('El modelo marca al destinatario con riesgo medio (%s/100)', v_score);
    END IF;
  END IF;

  -- Lee todos los límites de una vez
  SELECT jsonb_object_agg(rule_key, value) INTO r FROM risk.rules;

  -- Señal 1: velocidad
  SELECT count(*) INTO v_cnt_10m FROM transactions t
  WHERE t.payer_user_id = p_user
    AND t.txn_ts >= p_at - interval '10 minutes' AND t.txn_ts < p_at;
  IF v_cnt_10m >= (r->>'max_txn_10m')::NUMERIC THEN
    v_decision := 'STEP_UP';
    v_reasons := v_reasons || format('%s pagos en los últimos 10 minutos', v_cnt_10m);
  END IF;

  -- Señal 2: teléfono nuevo con monto alto
  SELECT d.first_seen_at, d.user_id INTO v_dev_first, v_dev_owner
  FROM devices d WHERE d.device_id = p_device;
  IF (v_dev_first IS NULL
      OR v_dev_first > p_at - make_interval(hours => (r->>'new_device_hours')::INT))
     AND p_amount > (r->>'new_device_amount_limit')::NUMERIC THEN
    v_decision := 'STEP_UP';
    v_reasons := v_reasons || 'Teléfono nuevo con un monto alto'::TEXT;
  END IF;

  -- Señal 3: teléfono de otro cliente
  v_new_payee := NOT EXISTS (
    SELECT 1 FROM transactions t
    WHERE t.payer_user_id = p_user AND t.payee_vpa = p_payee AND t.txn_ts < p_at);
  IF v_dev_owner IS NOT NULL AND v_dev_owner <> p_user THEN
    IF v_new_payee THEN
      v_decision := 'DECLINE';
      v_reasons := v_reasons || 'Teléfono asociado a otro cliente con destinatario nuevo'::TEXT;
    ELSE
      IF v_decision <> 'DECLINE' THEN
        v_decision := 'STEP_UP';
      END IF;
      v_reasons := v_reasons || 'Teléfono asociado a otro cliente'::TEXT;
    END IF;
  END IF;

  -- Gasto habitual: pagos exitosos de los últimos 30 días, antes de este
  SELECT avg(t.amount), count(*) INTO v_avg, v_hist FROM transactions t
  WHERE t.payer_user_id = p_user AND t.status = 'SUCCESS'
    AND t.txn_ts >= p_at - interval '30 days' AND t.txn_ts < p_at;

  v_hour := extract(hour FROM p_at AT TIME ZONE 'Asia/Kolkata');
  v_to_person := p_payee NOT LIKE '%@apbiz'
                 OR (r->>'new_payee_rules_p2p_only')::NUMERIC = 0;

  -- Señal 4: madrugada
  IF v_to_person
     AND v_new_payee
     AND v_hour BETWEEN 0 AND 4
     AND p_amount > (r->>'night_new_payee_limit')::NUMERIC THEN
    IF v_decision <> 'DECLINE' THEN
      v_decision := 'STEP_UP';
    END IF;
    v_reasons := v_reasons || 'Pago de madrugada de monto alto a un destinatario nuevo'::TEXT;
  END IF;

  -- Señal 5: gasto inusual
  IF v_to_person
     AND v_new_payee
     AND v_hist >= (r->>'min_history_payments')::NUMERIC
     AND p_amount > (r->>'amount_spike_x')::NUMERIC * v_avg
     AND p_amount >= (r->>'amount_spike_min')::NUMERIC THEN
    IF v_decision <> 'DECLINE' THEN
      v_decision := 'STEP_UP';
    END IF;
    v_reasons := v_reasons || 'Monto inusualmente alto respecto al historial del cliente'::TEXT;
  END IF;

  -- Sin señales graves
  RETURN QUERY SELECT v_decision, v_reasons;
END;
$$;

CREATE OR REPLACE FUNCTION risk.authorize_payment(
  p_user TEXT,
  p_amount NUMERIC,
  p_payee TEXT,
  p_device TEXT
) RETURNS TABLE (decision TEXT, reasons TEXT[], decision_id BIGINT, latency_ms NUMERIC)
LANGUAGE plpgsql VOLATILE AS $$
DECLARE
  t0   TIMESTAMPTZ := clock_timestamp();
  v_d  TEXT;
  v_r  TEXT[];
  v_id BIGINT;
  v_ms NUMERIC;
BEGIN
  -- #1 Decide
  SELECT e.decision, e.reasons INTO v_d, v_r
  FROM risk.evaluate_payment(p_user, p_amount, p_payee, p_device) e;

  -- #2 Mide, en milisegundos
  v_ms := round((extract(epoch FROM clock_timestamp() - t0) * 1000)::NUMERIC, 3);

  -- #3 Guarda
  INSERT INTO risk.payment_decisions
    (user_id, payee_vpa, amount, device_id, decision, reasons, latency_ms)
  VALUES (p_user, p_payee, p_amount, p_device, v_d, v_r, v_ms)
  RETURNING payment_decisions.decision_id INTO v_id;

  -- #4 Responde
  RETURN QUERY SELECT v_d, v_r, v_id, v_ms;
END;
$$;
