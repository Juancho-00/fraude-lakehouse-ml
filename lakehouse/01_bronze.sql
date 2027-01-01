-- Crear el esquema Bronze
CREATE SCHEMA IF NOT EXISTS workspace.atliq_bronze;

-- Crear la tabla de control watermark
CREATE TABLE IF NOT EXISTS workspace.atliq_bronze._watermarks (
  batch_id STRING,
  table_name STRING,
  last_updated_at TIMESTAMP,
  rows_copied BIGINT,
  status STRING,
  copied_at TIMESTAMP
);

-- Agregar restricción CHECK para validar los estados permitidos
ALTER TABLE workspace.atliq_bronze._watermarks
ADD CONSTRAINT chk_watermark_status CHECK (status IN ('OK', 'FALLIDO'));
