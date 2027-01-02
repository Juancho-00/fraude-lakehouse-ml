"""Bronze -> Silver: calidad de los pagos, versión vigente por llave e historia de clientes.

Proyecto de aprendizaje basado en el caso AtliqPay de codebasics; implementación propia.
"""
from pyspark import pipelines as dp
from pyspark.sql import functions as F

from utilidades.nombres import BRONZE, SILVER
from utilidades.reglas import REGLAS_PAGOS, marcar_reglas_rotas, normalizar_estado

COLUMNAS_CDC = ["_ingested_at", "_batch"]


def leer_bronze(tabla: str):
    """Lee solo los cambios nuevos. El CDC de la Fase 2 ya garantiza una fila por versión."""
    return spark.readStream.table(f"{BRONZE}.{tabla}_changes")


def version_vigente(tabla: str, llave: str, comentario: str) -> None:
    """Crea una tabla Silver con una fila por llave: la de updated_at más reciente (SCD1)."""
    dp.create_streaming_table(name=f"{SILVER}.{tabla}", comment=comentario)
    dp.create_auto_cdc_flow(
        target=f"{SILVER}.{tabla}",
        source=f"{BRONZE}.{tabla}_changes",
        keys=[llave],
        sequence_by=F.col("updated_at"),
        except_column_list=COLUMNAS_CDC,
        stored_as_scd_type=1,
    )


# ---------------------------------------------------------------- Pagos
@dp.temporary_view(comment="Pagos con el estado normalizado, antes de aplicar las reglas")
def pagos_normalizados():
    return normalizar_estado(leer_bronze("transactions"))


@dp.temporary_view(comment="Pagos que cumplen todas las reglas")
@dp.expect_all_or_drop(REGLAS_PAGOS)
def pagos_validos():
    return spark.readStream.table("pagos_normalizados")


@dp.table(
    name=f"{SILVER}.transactions_quarantine",
    comment="Versiones de pagos que rompieron alguna regla, con el nombre de cada regla",
)
def transactions_quarantine():
    pagos = marcar_reglas_rotas(spark.readStream.table("pagos_normalizados"))
    return pagos.where(F.size("reglas_rotas") > 0)


dp.create_streaming_table(
    name=f"{SILVER}.transactions", comment="Un pago válido por fila, en su versión vigente"
)
dp.create_auto_cdc_flow(
    target=f"{SILVER}.transactions",
    source="pagos_validos",
    keys=["txn_id"],
    sequence_by=F.col("updated_at"),
    except_column_list=COLUMNAS_CDC,
    stored_as_scd_type=1,
)

# ---------------------------------------------------------------- Clientes, con historia (SCD2)
dp.create_streaming_table(
    name=f"{SILVER}.users_history",
    comment="Todas las versiones de cada cliente: __START_AT y __END_AT marcan su vigencia",
)
dp.create_auto_cdc_flow(
    target=f"{SILVER}.users_history",
    source=f"{BRONZE}.users_changes",
    keys=["user_id"],
    sequence_by=F.col("updated_at"),
    except_column_list=COLUMNAS_CDC,
    stored_as_scd_type=2,
    # Solo estos cambios abren una versión nueva. Son los que importan en un robo de cuenta.
    track_history_column_list=["email", "phone", "upi_id", "city", "kyc_level", "status"],
)


@dp.materialized_view(name=f"{SILVER}.users", comment="Versión vigente de cada cliente")
def users():
    historia = spark.read.table(f"{SILVER}.users_history")
    return historia.where("__END_AT IS NULL").drop("__START_AT", "__END_AT")


# ---------------------------------------------------------------- Las demás: solo la versión vigente
version_vigente("devices", "device_id", "Teléfonos y su dueño")
version_vigente("payment_decisions", "decision_id", "Decisiones de Fraud Guard")
version_vigente("case_reviews", "txn_id", "Veredictos de los analistas")
version_vigente("fraud_truth", "txn_id", "Respuesta correcta del simulador; en la vida real no existe")
