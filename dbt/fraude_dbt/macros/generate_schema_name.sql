{# Usa el esquema tal como está escrito. Por defecto, dbt le antepone el del perfil. #}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {{ custom_schema_name or target.schema }}
{%- endmacro %}
