-- Mide en Bronze cuántos pagos rompen cada regla, ANTES de transformar.
-- Estos números son la referencia para comprobar que la cuarentena quedó completa.
-- Solo lee Bronze: no despierta Lakebase.
SELECT
  count(*)                                                      AS total,
  count_if(txn_id IS NULL)                                      AS sin_id,
  count_if(amount IS NULL OR amount <= 0)                       AS monto_invalido,
  -- Esta cifra baja cada día: una fecha futura deja de serlo cuando llega ese día.
  count_if(txn_ts > current_timestamp() + INTERVAL 10 MINUTES)  AS futuro_vs_ahora,
  -- Esta no cambia, y por eso es la regla que usa dbt.
  count_if(txn_ts > created_at + INTERVAL 10 MINUTES)           AS futuro_vs_creacion,
  count_if(status NOT IN ('SUCCESS', 'FAILED', 'DECLINED'))     AS estado_crudo_malo,
  count_if(upper(trim(status)) NOT IN ('SUCCESS', 'FAILED', 'DECLINED')) AS estado_limpio_malo
FROM workspace.atliq_bronze.transactions_changes;
