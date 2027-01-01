# Databricks notebook source
import uuid
from pyspark.sql import functions as F

spark.conf.set("spark.sql.session.timeZone", "UTC")

CATALOGO_ORIGEN = "atliq_pay_db"
BRONZE = "workspace.atliq_bronze"


def leer_cambios(tabla: str, desde: str, hasta: str):
    """Lee las filas modificadas en el rango (desde, hasta] desde el catálogo de Lakebase."""
    df = spark.table(f"{CATALOGO_ORIGEN}.{tabla}")
    return df.where(
        (F.col("updated_at") > F.lit(desde).cast("timestamp"))
        & (F.col("updated_at") <= F.lit(hasta).cast("timestamp"))
    )


def copiar_tabla(tabla: str, desde: str, hasta: str, batch_id: str) -> int:
    """Copia los cambios hacia Bronze en modo append y cuenta lo escrito desde Delta."""
    df = (
        leer_cambios(tabla, desde, hasta)
        .withColumn("_ingested_at", F.current_timestamp())
        .withColumn("_batch", F.lit(batch_id))
    )

    nombre_tabla = tabla.split(".")[1]
    destino = f"{BRONZE}.{nombre_tabla}_changes"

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
