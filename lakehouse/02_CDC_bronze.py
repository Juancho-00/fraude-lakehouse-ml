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


def correr_cdc(tablas: list[str]) -> None:
    """Orquesta la ingesta CDC para una lista de tablas con aislamiento de fallos y auditoría."""
    batch_id = uuid.uuid4().hex[:8]
    hasta_val = spark.sql(
        "SELECT date_format(current_timestamp(), 'yyyy-MM-dd HH:mm:ss.SSSSSS')"
    ).first()[0]
    hasta = f"{hasta_val}+00:00"

    print(f"=== Iniciando corrida CDC | Lote: {batch_id} | Corte: {hasta} ===")
    fallidas = []

    for tabla in tablas:
        desde = leer_marca(tabla)
        try:
            filas = copiar_tabla(tabla, desde, hasta, batch_id)
            nombre_tabla = tabla.split(".")[1]
            destino = f"{BRONZE}.{nombre_tabla}_changes"

            max_upd = (
                spark.table(destino)
                .select(F.date_format(F.max("updated_at"), "yyyy-MM-dd HH:mm:ss.SSSSSS"))
                .first()[0]
            )
            marca_nueva = f"{max_upd}+00:00" if max_upd else desde

            guardar_marca(tabla, marca_nueva, filas, batch_id, "OK")
            print(
                f"[OK]      {tabla}: {filas:,} filas | nueva marca: {marca_nueva}")

        except Exception as e:
            guardar_marca(tabla, desde, 0, batch_id, "FALLIDO")
            fallidas.append(tabla)
            print(f"[FALLIDO] {tabla}: 0 filas | error: {e}")

    if fallidas:
        raise RuntimeError(
            f"Corrida CDC {batch_id} finalizó con errores en: {', '.join(fallidas)}")

# COMMAND ----------


correr_cdc(list(LLAVES))
