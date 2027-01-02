-- Única tabla que llama a la IA, una vez por versión de queja. Guarda la respuesta cruda.
-- full_refresh=false: ni "dbt build --full-refresh" puede vaciarla y volver a gastar cuota.
{{ config(incremental_strategy='append', full_refresh=false) }}

select
    b.complaint_id, b.txn_id, b.user_id, b.raised_at, b.channel, b.message, b.created_at, b.updated_at,
    ai_classify(b.message, '{
        "account_takeover": "Someone else entered the customer\'s account or phone and made payments the customer did not make",
        "phishing": "The customer was tricked into paying or sharing a code, by a fake call, link, message or offer",
        "service_issue": "A problem with the service: failed or double payment, missing refund, wrong amount. No fraud",
        "other": "Anything else, or not enough information to decide"
    }', map('version', '2.1')) as ai_response
from {{ source('bronze', 'complaints_changes') }} b
{% if is_incremental() %}
left anti join {{ this }} ya on ya.complaint_id = b.complaint_id and ya.updated_at = b.updated_at
{% endif %}
