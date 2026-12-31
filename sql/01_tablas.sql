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