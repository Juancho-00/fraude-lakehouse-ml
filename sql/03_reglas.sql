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

  -- Sin señales graves
  RETURN QUERY SELECT v_decision, v_reasons;
END;
$$;