{{ config(unique_key='decision_id') }}

{{ version_vigente(source('bronze', 'payment_decisions_changes'), 'decision_id') }}
