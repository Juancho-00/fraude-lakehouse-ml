"""Quejas de clientes clasificadas con IA.

Dos tablas a propósito: la primera guarda la respuesta cruda y es la única que llama a la IA;
la segunda la interpreta. Cambiar la interpretación no vuelve a gastar cuota.
"""
import json

from pyspark import pipelines as dp
from pyspark.sql import functions as F

from utilidades.nombres import BRONZE, SILVER

CATEGORIAS = {
    "account_takeover": "Someone else entered the customer's account or phone and made payments the customer did not make",
    "phishing": "The customer was tricked into paying or sharing a code, by a fake call, link, message or offer",
    "service_issue": "A problem with the service: failed or double payment, missing refund, wrong amount. No fraud",
    "other": "Anything else, or not enough information to decide",
}
ETIQUETAS = json.dumps(CATEGORIAS).replace("'", "\\'")


@dp.table(
    name=f"{SILVER}.complaints_ai_log",
    comment="Respuesta cruda de la IA, una llamada por versión de queja",
    # Un full refresh no puede vaciar esta tabla: evita pagar otra vez todas las llamadas.
    table_properties={"pipelines.reset.allowed": "false"},
)
def complaints_ai_log():
    return (
        spark.readStream.table(f"{BRONZE}.complaints_changes")
        .drop("_ingested_at", "_batch")
        .withColumn(
            "ai_response",
            F.expr(f"ai_classify(message, '{ETIQUETAS}', map('version', '2.1'))"),
        )
    )


@dp.materialized_view(
    name=f"{SILVER}.complaints_ai", comment="Una fila por queja, con la categoría que asignó la IA"
)
def complaints_ai():
    return spark.sql(f"""
        SELECT complaint_id, txn_id, user_id, raised_at, channel, message,
               ai_response:response[0].value::STRING AS ai_category,
               ai_response:error_message::STRING     AS ai_error
        FROM {SILVER}.complaints_ai_log
        QUALIFY row_number() OVER (PARTITION BY complaint_id ORDER BY updated_at DESC) = 1
    """)
