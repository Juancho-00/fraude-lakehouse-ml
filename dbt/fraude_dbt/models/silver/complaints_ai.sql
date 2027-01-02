{{ config(materialized='table') }}

select
    complaint_id, txn_id, user_id, raised_at, channel, message,
    ai_response:response[0].value::string as ai_category,
    ai_response:error_message::string     as ai_error
from {{ ref('complaints_ai_log') }}
qualify row_number() over (partition by complaint_id order by updated_at desc) = 1
