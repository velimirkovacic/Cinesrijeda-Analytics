
{% macro get_incremental_columns(
    unique_keys,
    relation=this,
    excluded_columns=['date_created', 'date_modified', 'date_extracted']
) %}

    {% set columns = [] %}

    {% if is_incremental() %}

        {% set all_columns = adapter.get_columns_in_relation(relation) %}

        {% set excluded = (
            excluded_columns + unique_keys
        ) | map('lower') | list %}

        {% for col in all_columns %}
            {% if col.name | lower not in excluded %}
                {% do columns.append(col.name) %}
            {% endif %}
        {% endfor %}

    {% endif %}

    {{ return(columns) }}

{% endmacro %}
