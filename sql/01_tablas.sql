CREATE TABLE IF NOT EXISTS users(
    user_id TEXT PRIMARY KEY,
    full_name TEXT NOT NULL,
    phone TEXT NOT NULL,
    email TEXT NOT NULL,
    upi_id TEXT NOT NULL UNIQUE,
    city TEXT NOT NULL,
    kyc_level TEXT NOT NULL DEFAULT 'min',
    status TEXT NOT NULL DEFAULT 'active',
    signup_ts TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS devices(
    device_id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    device_model TEXT NOT NULL,
    first_seen_at TIMESTAMPTZ NOT NULL,
    last_seen_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS transactions(
    txn_id TEXT PRIMARY KEY,
    txn_ts TIMESTAMPTZ NOT NULL,
    payer_user_id TEXT NOT NULL,
    payee_vpa TEXT NOT NULL,
    payee_type TEXT NOT NULL,
    payee_name TEXT,
    amount NUMERIC(12,2) NOT NULL,
    device_id TEXT NOT NULL,
    city TEXT,
    status TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS ix_txn_payer ON transactions(payer_user_id, txn_ts);
CREATE INDEX IF NOT EXISTS ix_txn_pair  ON transactions(payer_user_id, payee_vpa);
CREATE INDEX IF NOT EXISTS ix_txn_payee ON transactions(payee_vpa, txn_ts);

CREATE TABLE IF NOT EXISTS complaints(
    complaint_id TEXT PRIMARY KEY,
    txn_id TEXT NOT NULL,
    user_id TEXT NOT NULL,
    raised_at TIMESTAMPTZ NOT NULL,
    channel TEXT NOT NULL,
    message TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE SCHEMA IF NOT EXISTS sim;
CREATE TABLE IF NOT EXISTS sim.fraud_truth (
  txn_id TEXT PRIMARY KEY,
  pattern TEXT NOT NULL,                  
  incident_id TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS sim.actors (actor_id TEXT PRIMARY KEY, role TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS sim.settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);

CREATE OR REPLACE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_updated
BEFORE UPDATE ON users
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_updated
BEFORE UPDATE ON devices
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_updated
BEFORE UPDATE ON transactions
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_updated
BEFORE UPDATE ON complaints
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_updated
BEFORE UPDATE ON sim.fraud_truth
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE INDEX IF NOT EXISTS ix_upd_users ON users(updated_at);
CREATE INDEX IF NOT EXISTS ix_upd_devices ON devices(updated_at);
CREATE INDEX IF NOT EXISTS ix_upd_transactions ON transactions(updated_at);
CREATE INDEX IF NOT EXISTS ix_upd_complaints ON complaints(updated_at);
CREATE INDEX IF NOT EXISTS ix_upd_sim_fraud_truth ON sim.fraud_truth(updated_at);
