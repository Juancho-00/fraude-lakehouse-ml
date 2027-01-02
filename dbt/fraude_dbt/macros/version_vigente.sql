{# Una fila por llave: la de updated_at más reciente. Reemplaza a create_auto_cdc_flow con SCD1. #}
{% macro version_vigente(relacion, llave) %}
select * except (_batch)
from {{ relacion }}
where {{ solo_nuevos() }}
qualify row_number() over (partition by {{ llave }} order by updated_at desc) = 1
{% endmacro %}

{# Marca de agua. El coalesce importa: en una tabla vacía max() es NULL y no entraría nada nunca. #}
{% macro solo_nuevos() %}
{%- if is_incremental() -%}
_ingested_at > (select coalesce(max(_ingested_at), timestamp '1970-01-01') from {{ this }})
{%- else -%}
true
{%- endif -%}
{% endmacro %}
