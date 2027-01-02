"""Silver -> Gold. Las consultas están en utilidades/consultas_gold.py."""
from pyspark import pipelines as dp

from utilidades import consultas_gold
from utilidades.nombres import GOLD, SILVER

TABLAS = {
    "payment_features": "Variables del modelo: una fila por pago, solo con información previa al pago",
    "receiver_profile": "Foto actual de cada cliente como receptor de dinero. No usar para entrenar",
    "fraud_labels": "is_fraud por pago: primero el analista, luego la respuesta del simulador",
    "daily_summary": "Una fila por día de India: pagos, fraude, dinero detenido, quejas y cuarentena",
}


def publicar(nombre: str, comentario: str) -> None:
    @dp.materialized_view(name=f"{GOLD}.{nombre}", comment=comentario)
    def _tabla():
        return spark.sql(getattr(consultas_gold, nombre)(SILVER))


for _nombre, _comentario in TABLAS.items():
    publicar(_nombre, _comentario)
