-- Esquemas de las capas Silver y Gold. Se ejecuta una sola vez, antes del primer despliegue.
CREATE SCHEMA IF NOT EXISTS workspace.atliq_silver
  COMMENT 'Datos limpios: una versión vigente por llave, historia de clientes y cuarentena';

CREATE SCHEMA IF NOT EXISTS workspace.atliq_gold
  COMMENT 'Variables del modelo, etiquetas y resumen diario';
