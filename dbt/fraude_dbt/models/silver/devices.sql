{{ config(unique_key='device_id') }}

{{ version_vigente(source('bronze', 'devices_changes'), 'device_id') }}
