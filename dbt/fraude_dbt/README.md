# fraude_dbt

Transformación y validaciones oficiales del proyecto: lee `workspace.atliq_bronze` y escribe
`workspace.atliq_dbt_silver` y `workspace.atliq_dbt_gold`, las tablas que usan las fases siguientes.
El pipeline declarativo de `lakehouse/pipeline` se conserva solo como referencia.

## Cómo se ejecuta

Desde PowerShell, en esta carpeta. El token dura una hora y no se guarda en ningún archivo.

```powershell
$env:DATABRICKS_HOST = "https://<tu-workspace>.cloud.databricks.com"
$env:DATABRICKS_HTTP_PATH = "/sql/1.0/warehouses/<id-del-warehouse>"
$env:DBT_ENV_SECRET_TOKEN = (databricks auth token -p fraude-dev | ConvertFrom-Json).access_token
$env:PYTHON_DOTENV_DISABLED = "1"
$env:PYTHONUTF8 = "1"
uvx --python 3.12 --with dbt-databricks==1.13.2 --from dbt-core==1.12.8 dbt build
```

- `uvx` corre dbt en un entorno aparte: `dbt-databricks` y este repo piden versiones incompatibles de `databricks-sdk`.
- `PYTHON_DOTENV_DISABLED` evita que dbt lea el `.env` del repo.

## Costo de IA

`complaints_ai_log` llama a `ai_classify` una vez por versión de queja. En un entorno nuevo, el primer
build clasifica todas. Después, solo las nuevas, y `--full-refresh` no la vacía.

## Validaciones

- **Unitarias**, con datos inventados: cada regla de calidad y cada variable sin fuga de información.
- **De datos**: llaves únicas, valores permitidos, ningún pago, cliente o queja perdidos, y Gold cuadra con Silver.
