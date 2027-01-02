# Databricks notebook source
import uuid
from pyspark.sql import functions as F

spark.conf.set("spark.sql.session.timeZone", "UTC")

CATALOGO_ORIGEN = "atliq_pay_db"
BRONZE = "workspace.atliq_bronze"
MINUTOS_RELECTURA = 5

LLAVES = {
    "public.users": "user_id",
    "public.devices": "device_id",
    "public.transactions": "txn_id",
    "public.complaints": "complaint_id",
    "risk.payment_decisions": "decision_id",
    "risk.case_reviews": "txn_id",
    "sim.fraud_truth": "txn_id",
}


def leer_cambios(tabla: str, desde: str, hasta: str):
    """Lee las filas modificadas en el rango (desde - 5 min, hasta] desde Lakebase."""
    df = spark.table(f"{CATALOGO_ORIGEN}.{tabla}")
    limite_inferior = F.lit(desde).cast("timestamp") - \
        F.expr(f"INTERVAL {MINUTOS_RELECTURA} MINUTES")
    limite_superior = F.lit(hasta).cast("timestamp")
    return df.where(
        (F.col("updated_at") > limite_inferior)
        & (F.col("updated_at") <= limite_superior)
    )


def copiar_tabla(tabla: str, desde: str, hasta: str, batch_id: str) -> int:
    """Relee con ventana de seguridad, descarta versiones ya existentes en Bronze y guarda en append."""
    df = leer_cambios(tabla, desde, hasta)
    llave = LLAVES[tabla]

    nombre_tabla = tabla.split(".")[1]
    destino = f"{BRONZE}.{nombre_tabla}_changes"

    if spark.catalog.tableExists(destino):
        existentes = spark.table(destino).select(llave, "updated_at")
        df = df.join(existentes, on=[llave, "updated_at"], how="left_anti")

    df = (
        df.withColumn("_ingested_at", F.current_timestamp())
        .withColumn("_batch", F.lit(batch_id))
    )

    df.write.mode("append").saveAsTable(destino)

    return spark.table(destino).where(F.col("_batch") == batch_id).count()


def leer_marca(tabla: str) -> str:
    """Devuelve la última marca de agua OK en formato ISO UTC, o 1970-01-01 si no existe."""
    val = (
        spark.table(f"{BRONZE}._watermarks")
        .where((F.col("table_name") == tabla) & (F.col("status") == "OK"))
        .select(F.date_format(F.max("last_updated_at"), "yyyy-MM-dd HH:mm:ss.SSSSSS"))
        .first()[0]
    )
    return f"{val}+00:00" if val else "1970-01-01 00:00:00+00:00"


def guardar_marca(tabla: str, marca: str, filas: int, batch_id: str, status: str) -> None:
    """Registra el resultado de una corrida CDC en la tabla de auditoría _watermarks."""
    spark.sql(
        f"""
        INSERT INTO {BRONZE}._watermarks
          (batch_id, table_name, last_updated_at, rows_copied, status, copied_at)
        VALUES
          (:batch_id, :tabla, CAST(:marca AS TIMESTAMP), :filas, :status, current_timestamp())
        """,
        args={
            "batch_id": batch_id,
            "tabla": tabla,
            "marca": marca,
            "filas": filas,
            "status": status,
        },
    )

# COMMAND ----------


# Prueba 1: Carga inicial completa -> Esperado: 959
b1 = uuid.uuid4().hex[:8]
f1 = copiar_tabla("sim.fraud_truth", "1970-01-01 00:00:00+00:00",
                  "2027-01-01 23:59:59+00:00", b1)
print(f"Prueba 1 (inicial): {f1} filas")

# COMMAND ----------

# Prueba 2: Releer desde el max(updated_at) de Bronze -> Esperado: 0
marca_bronze = (
    spark.table(f"{BRONZE}.fraud_truth_changes")
    .select(F.date_format(F.max("updated_at"), "yyyy-MM-dd HH:mm:ss.SSSSSS"))
    .first()[0]
) + "+00:00"

b2 = uuid.uuid4().hex[:8]
f2 = copiar_tabla("sim.fraud_truth", marca_bronze,
                  "2027-01-01 23:59:59+00:00", b2)
print(f"Prueba 2 (releer sin cambios desde {marca_bronze}): {f2} filas")

# COMMAND ----------

# Prueba 3: Simular fila atrasada (borramos 1 fila de Bronze y reejecutamos) -> Esperado: 1
txn_borrar = spark.table(
    f"{BRONZE}.fraud_truth_changes").select("txn_id").first()[0]
spark.sql(
    f"DELETE FROM {BRONZE}.fraud_truth_changes WHERE txn_id = '{txn_borrar}'")

b3 = uuid.uuid4().hex[:8]
f3 = copiar_tabla("sim.fraud_truth", marca_bronze,
                  "2027-01-01 23:59:59+00:00", b3)
print(f"Prueba 3 (recuperar fila atrasada {txn_borrar}): {f3} fila")

# Verificar estado final: 959 filas y 959 txn_id distintos
display(spark.sql(f"""
SELECT count(*) AS total_filas, count(DISTINCT txn_id) AS txn_id_distintos
FROM {BRONZE}.fraud_truth_changes
"""))

# COMMAND ----------

# Limpieza: ejecutar SOLO después de confirmar los resultados 959, 0 y 1
# spark.sql(f"DROP TABLE IF EXISTS {BRONZE}.fraud_truth_changes")
