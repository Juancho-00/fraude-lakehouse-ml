{{ config(unique_key='txn_id') }}

{{ version_vigente(source('bronze', 'fraud_truth_changes'), 'txn_id') }}
