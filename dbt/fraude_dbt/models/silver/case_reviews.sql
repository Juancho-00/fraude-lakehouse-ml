{{ config(unique_key='txn_id') }}

{{ version_vigente(source('bronze', 'case_reviews_changes'), 'txn_id') }}
