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

