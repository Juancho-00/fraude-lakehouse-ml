CREATE SCHEMA IF NOT EXISTS risk;
CREATE TABLE IF NOT EXISTS risk.rules(
    rule_key TEXT PRIMARY KEY,
    value NUMERIC NOT NULL,
    description TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO risk.rules (rule_key, value, description) VALUES
  ('max_txn_10m', 5, 'Pagos previos en 10 minutos a partir de los cuales se pide verificación'),
  ('new_device_hours', 24, 'Horas desde el primer uso durante las cuales un dispositivo se considera nuevo'),
  ('new_device_amount_limit', 10000, 'Monto máximo permitido sin pedir verificación cuando se paga desde un dispositivo nuevo'),
  ('night_new_payee_limit', 5000, 'Monto máximo permitido entre medianoche y 5 a. m. para pagarle a un destinatario nuevo'),
  ('amount_spike_x', 10, 'Número de veces que un pago debe superar el gasto promedio habitual para considerarse inusual'),
  ('amount_spike_min', 10000, 'Monto mínimo a partir del cual se evalúa si el pago es un gasto inusual'),
  ('new_payee_rules_p2p_only', 1, 'Indica si las reglas de madrugada y gasto inusual aplican solo a transferencias entre personas (1 = sí)'),
  ('min_history_payments', 3, 'Cantidad mínima de pagos previos requeridos para calcular el gasto habitual del usuario')
ON CONFLICT (rule_key) DO NOTHING;

CREATE TABLE IF NOT EXISTS risk.payee_blocklist (
  payee_vpa TEXT PRIMARY KEY,
  reason TEXT NOT NULL,
  added_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS risk.payment_decisions (
  decision_id BIGSERIAL PRIMARY KEY,
  decided_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  user_id TEXT NOT NULL,
  payee_vpa TEXT NOT NULL,
  amount NUMERIC(12,2) NOT NULL,
  device_id TEXT,
  decision TEXT NOT NULL CHECK (decision IN ('APPROVE', 'STEP_UP', 'DECLINE')),
  reasons TEXT[] NOT NULL,
  latency_ms NUMERIC(8,3),
  txn_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS risk.case_reviews (
  txn_id TEXT PRIMARY KEY,
  verdict TEXT NOT NULL CHECK (verdict IN ('genuine', 'fraud')),
  reviewed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS risk.account_reviews (
  payee_vpa TEXT PRIMARY KEY,
  verdict TEXT NOT NULL CHECK (verdict IN ('cleared')),
  reviewed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE TRIGGER trg_updated
BEFORE UPDATE ON risk.payment_decisions
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_updated
BEFORE UPDATE ON risk.case_reviews
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE INDEX IF NOT EXISTS ix_decisions_time ON risk.payment_decisions(decided_at);
CREATE INDEX IF NOT EXISTS ix_decisions_txn ON risk.payment_decisions(txn_id);
CREATE INDEX IF NOT EXISTS ix_upd_risk_payment_decisions ON risk.payment_decisions(updated_at);
CREATE INDEX IF NOT EXISTS ix_upd_risk_case_reviews ON risk.case_reviews(updated_at);