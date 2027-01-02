{# Único lugar donde se definen las reglas de calidad: las usan Silver y la cuarentena.
   La fecha se compara con created_at y no con la hora actual: así el resultado no cambia al reprocesar.
   En SQL, NULL > 0 no es falso, es NULL. El coalesce hace que un dato vacío rompa la regla. #}
{% macro reglas_rotas() %}
{%- set reglas = {
    "tiene_id": "txn_id is not null",
    "monto_positivo": "amount > 0",
    "fecha_no_futura": "txn_ts <= created_at + interval 10 minutes",
    "estado_conocido": "status in ('SUCCESS', 'FAILED', 'DECLINED')",
} -%}
array_compact(array(
{%- for nombre, condicion in reglas.items() %}
    case when not coalesce({{ condicion }}, false) then '{{ nombre }}' end{{ "," if not loop.last }}
{%- endfor %}
))
{% endmacro %}
