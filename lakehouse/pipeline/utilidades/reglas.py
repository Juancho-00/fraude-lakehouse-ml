"""Reglas de calidad de los pagos."""
from pyspark.sql import DataFrame
from pyspark.sql import functions as F

_CONDICIONES = {
    "tiene_id": "txn_id IS NOT NULL",
    "monto_positivo": "amount > 0",
    # Se compara con created_at y no con la hora actual: así el resultado es el mismo
    # hoy, mañana o después de reprocesar todo.
    "fecha_no_futura": "txn_ts <= created_at + INTERVAL 10 MINUTES",
    "estado_conocido": "status IN ('SUCCESS', 'FAILED', 'DECLINED')",
}

# En SQL, NULL > 0 no es falso, es NULL. Con coalesce, un dato vacío rompe la regla.
REGLAS_PAGOS = {
    nombre: f"coalesce({condicion}, false)" for nombre, condicion in _CONDICIONES.items()
}


def normalizar_estado(pagos: DataFrame) -> DataFrame:
    """Corrige solo lo que no es ambiguo: 'success ' únicamente puede ser SUCCESS."""
    return pagos.withColumn("status", F.upper(F.trim("status")))


def marcar_reglas_rotas(pagos: DataFrame) -> DataFrame:
    """Agrega reglas_rotas: la lista de reglas que incumple cada pago (vacía si está bien)."""
    rotas = [
        F.when(~F.expr(condicion), F.lit(nombre)) for nombre, condicion in REGLAS_PAGOS.items()
    ]
    return pagos.withColumn("reglas_rotas", F.array_compact(F.array(*rotas)))
