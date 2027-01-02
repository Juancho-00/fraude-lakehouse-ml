# Pipeline declarativo (versión de referencia)

La versión oficial de Silver, Gold y sus validaciones es [dbt/fraude_dbt](../../dbt/fraude_dbt/README.md).

Este pipeline no se programa ni se mantiene. Se conserva para comparar los dos enfoques: el 1 de enero
de 2027 dio los mismos resultados que dbt en 13 tablas, fila por fila (`lakehouse/pruebas/comparar_dbt.sql`).
Si el CDC trae datos nuevos y solo corre dbt, esa comparación dejará de dar 0.
