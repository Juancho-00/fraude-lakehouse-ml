import os
import sys
from pathlib import Path

# Usa tu perfil de este proyecto, no el DEFAULT
os.environ["DATABRICKS_CONFIG_PROFILE"] = "fraude-dev"

# Permite importar el simulador, que no está en el repo
RAIZ = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RAIZ / "_referencia" /
                "codebasics" / "atliq-fraud-demo"))


def main():
    import simulator
    from config import HISTORY_DAYS, HISTORY_PAYMENTS, N_SHOPS, N_USERS, SEED, pg_connect

    with pg_connect() as conn:
        base, pagos = conn.execute(
            "SELECT current_database(), count(*) FROM transactions"
        ).fetchone()

    print(f"Base: {base} | pagos actuales: {pagos:,}")

    # Freno de seguridad para no sobrescribir una base ya poblada
    if pagos > 1000:
        sys.exit(
            f"Freno activado: transactions ya tiene {pagos:,} pagos (límite: 1,000). No cargo nada.")

    simulator.seed_database(
        pg_connect, n_users=N_USERS, n_shops=N_SHOPS, days=HISTORY_DAYS,
        target_txns=HISTORY_PAYMENTS, seed=SEED,
    )


if __name__ == "__main__":
    main()
