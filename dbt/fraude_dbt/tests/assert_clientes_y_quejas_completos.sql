-- Ningún cliente ni queja de Bronze puede faltar en Silver. Devuelve los que faltan.
(select user_id as id from {{ source('bronze', 'users_changes') }} except select user_id from {{ ref('users') }})
union all
(select complaint_id from {{ source('bronze', 'complaints_changes') }} except select complaint_id from {{ ref('complaints_ai') }})
