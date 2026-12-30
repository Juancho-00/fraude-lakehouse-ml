import psycopg
from databricks.sdk import WorkspaceClient

PERFIL = "fraude-dev"
ENDPOINT = "projects/fraude-lakehouse/branches/production/endpoints/primary"
BASE = "databricks_postgres"

# 1 Entrar a Databricks
w = WorkspaceClient(profile=PERFIL)

# 2 Buscar la dirección del servidor
endpoint = w.postgres.get_endpoint(name=ENDPOINT)
host = endpoint.status.hosts.host

# 3 Averiguar usuario
usuario = w.current_user.me().user_name

# 4 Pedir el token temporal
token = w.postgres.generate_database_credential(endpoint=ENDPOINT).token

# 5 Conectar y consulta
with psycopg.connect(
    host=host,
    dbname=BASE,
    user=usuario,
    password=token,
    sslmode="require"
) as conn:
    fila = conn.execute("SELECT current_database(), current_user").fetchone()
    print(fila)
