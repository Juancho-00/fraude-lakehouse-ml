BEGIN;

-- A. Datos de prueba
INSERT INTO users (user_id, full_name, phone, email, upi_id, city, status, signup_ts) VALUES
  ('U_PRUEBA1', 'Cliente Normal',    '3000000001', 'uno@mail.example',    'uno@atliq',    'Bogota', 'active',  now()),
  ('U_PRUEBA2', 'Cliente Congelado', '3000000002', 'dos@mail.example',    'dos@atliq',    'Bogota', 'blocked', now()),
  ('U_PRUEBA3', 'Cliente Rapido',    '3000000003', 'tres@mail.example',   'tres@atliq',   'Bogota', 'active',  now()),
  ('U_PRUEBA4', 'Cliente Habitual',  '3000000004', 'cuatro@mail.example', 'cuatro@atliq', 'Bogota', 'active',  now())
ON CONFLICT DO NOTHING;

INSERT INTO risk.payee_blocklist (payee_vpa, reason)
VALUES ('mula@atliq', 'Prueba')
ON CONFLICT DO NOTHING;

INSERT INTO devices (device_id, user_id, device_model, first_seen_at, last_seen_at) VALUES
  ('D_PRUEBA1', 'U_PRUEBA1', 'Modelo A', '2026-12-01', '2026-12-01'),
  ('D_PRUEBA2', 'U_PRUEBA2', 'Modelo B', '2026-12-01', '2026-12-01'),
  ('D_PRUEBA3', 'U_PRUEBA3', 'Modelo C', '2026-12-01', '2026-12-01'),
  ('D_PRUEBA4', 'U_PRUEBA4', 'Modelo D', '2026-12-01', '2026-12-01')
ON CONFLICT DO NOTHING;

-- Un pago anterior de U_PRUEBA1: hace que conocido@atliq no sea nuevo
INSERT INTO transactions (txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, amount, device_id, status)
VALUES ('T_CONOCIDO', '2026-12-20 12:00+05:30', 'U_PRUEBA1', 'conocido@atliq', 'P2P', 250, 'D_PRUEBA1', 'SUCCESS')
ON CONFLICT DO NOTHING;

-- Cinco pagos seguidos de U_PRUEBA3, de 11:51 a 11:55
INSERT INTO transactions (txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, amount, device_id, status)
SELECT 'T_VEL' || n, '2027-01-01 11:50+05:30'::TIMESTAMPTZ + n * interval '1 minute',
       'U_PRUEBA3', 'tienda@apbiz', 'P2M', 250, 'D_PRUEBA3', 'SUCCESS'
FROM generate_series(1, 5) n
ON CONFLICT DO NOTHING;

-- Tres pagos de U_PRUEBA4: su gasto habitual es 1500
INSERT INTO transactions (txn_id, txn_ts, payer_user_id, payee_vpa, payee_type, amount, device_id, status)
SELECT 'T_HAB' || n, '2026-12-15 12:00+05:30'::TIMESTAMPTZ + n * interval '1 day',
       'U_PRUEBA4', 'tienda@apbiz', 'P2M', 1500, 'D_PRUEBA4', 'SUCCESS'
FROM generate_series(1, 3) n
ON CONFLICT DO NOTHING;

-- B. Riesgo simulado (en la Fase 5 lo entrega el modelo)
CREATE TABLE serving.account_risk (payee_vpa TEXT PRIMARY KEY, risk_level TEXT, risk_score INT);

INSERT INTO serving.account_risk VALUES
  ('alto@atliq',       'high',   92),
  ('medio@atliq',      'medium', 60),
  ('descartado@atliq', 'high',   90);

INSERT INTO risk.account_reviews (payee_vpa, verdict)
VALUES ('descartado@atliq', 'cleared')
ON CONFLICT DO NOTHING;

-- C. Casos: todas las filas deben salir con ok = true
SELECT c.caso, c.prueba, c.esperado, e.decision AS obtenido, c.esperado = e.decision AS ok, e.reasons
FROM (VALUES
  (1,  'cliente inexistente',                   'DECLINE', 'U_NOEXISTE', 250,   'tienda@apbiz',     'D_PRUEBA1', '2027-01-01 12:00+05:30'),
  (2,  '4 pagos previos',                       'APPROVE', 'U_PRUEBA3',  250,   'tienda@apbiz',     'D_PRUEBA3', '2027-01-01 11:55+05:30'),
  (3,  '5 pagos previos',                       'STEP_UP', 'U_PRUEBA3',  250,   'tienda@apbiz',     'D_PRUEBA3', '2027-01-01 12:00+05:30'),
  (4,  'telefono nuevo y monto alto',           'STEP_UP', 'U_PRUEBA1',  25000, 'amigo@atliq',      'D_NUEVO',   '2027-01-01 12:00+05:30'),
  (5,  'telefono ajeno, destinatario nuevo',    'DECLINE', 'U_PRUEBA1',  250,   'amigo@atliq',      'D_PRUEBA2', '2027-01-01 12:00+05:30'),
  (6,  'telefono ajeno, destinatario conocido', 'STEP_UP', 'U_PRUEBA1',  250,   'conocido@atliq',   'D_PRUEBA2', '2027-01-01 12:00+05:30'),
  (7,  'persona nueva a las 4:59',              'STEP_UP', 'U_PRUEBA1',  6000,  'amigo@atliq',      'D_PRUEBA1', '2027-01-01 04:59+05:30'),
  (8,  'persona nueva a las 5:00',              'APPROVE', 'U_PRUEBA1',  6000,  'amigo@atliq',      'D_PRUEBA1', '2027-01-01 05:00+05:30'),
  (9,  'tienda a las 4:59',                     'APPROVE', 'U_PRUEBA1',  6000,  'tienda@apbiz',     'D_PRUEBA1', '2027-01-01 04:59+05:30'),
  (10, 'mas de 10 veces lo habitual',           'STEP_UP', 'U_PRUEBA4',  16000, 'amigo@atliq',      'D_PRUEBA4', '2027-01-01 12:00+05:30'),
  (11, 'exactamente 10 veces',                  'APPROVE', 'U_PRUEBA4',  15000, 'amigo@atliq',      'D_PRUEBA4', '2027-01-01 12:00+05:30'),
  (12, 'monto alto con poco historial',         'APPROVE', 'U_PRUEBA1',  16000, 'amigo@atliq',      'D_PRUEBA1', '2027-01-01 12:00+05:30'),
  (13, 'una senal leve no tapa una grave',      'DECLINE', 'U_PRUEBA4',  16000, 'amigo@atliq',      'D_PRUEBA2', '2027-01-01 02:00+05:30'),
  (14, 'cuenta congelada',                      'DECLINE', 'U_PRUEBA2',  250,   'tienda@apbiz',     'D_PRUEBA2', '2027-01-01 12:00+05:30'),
  (15, 'modelo: riesgo alto',                   'DECLINE', 'U_PRUEBA1',  250,   'alto@atliq',       'D_PRUEBA1', '2027-01-01 12:00+05:30'),
  (16, 'modelo: riesgo medio',                  'STEP_UP', 'U_PRUEBA1',  250,   'medio@atliq',      'D_PRUEBA1', '2027-01-01 12:00+05:30'),
  (17, 'modelo: descartado por un analista',    'APPROVE', 'U_PRUEBA1',  250,   'descartado@atliq', 'D_PRUEBA1', '2027-01-01 12:00+05:30'),
  (18, 'destinatario bloqueado',                'DECLINE', 'U_PRUEBA1',  250,   'mula@atliq',       'D_PRUEBA1', '2027-01-01 12:00+05:30')
) AS c(caso, prueba, esperado, usuario, monto, destino, telefono, momento)
CROSS JOIN LATERAL risk.evaluate_payment(
  c.usuario, c.monto, c.destino, c.telefono, c.momento::TIMESTAMPTZ) e
ORDER BY c.caso;

ROLLBACK;