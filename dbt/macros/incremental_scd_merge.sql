
{% macro get_incremental_scd_merge_sql(arg_dict) %}

    {% set target_relation = arg_dict["target_relation"] %}
    {% set temp_relation = arg_dict["temp_relation"] %}
    {% set unique_key = arg_dict["unique_key"] %}
    {% set dest_columns = arg_dict["dest_columns"] %}

    {# Support both single and composite unique keys #}
    {% if unique_key is string %}
        {% set unique_key = [unique_key] %}
    {% endif %}

    {# Get all columns except the timestamp and key columns #}
    {% set update_columns = [] %}

    {% for col in dest_columns %}
        {% set col_name = col.name %}

        {% if col_name | lower not in ['date_created', 'date_modified']
              and col_name | lower not in (unique_key | map('lower') | list) %}
            {% do update_columns.append(col_name) %}
        {% endif %}
    {% endfor %}

    {% set quoted_columns = [] %}
    {% set comparison_conditions = [] %}
    {% set update_statements = [] %}

    {% for col in dest_columns %}
        {% do quoted_columns.append(col.quoted) %}
    {% endfor %}

    {% for col in update_columns %}
        {% set quoted_col = adapter.quote(col) %}

        {% do comparison_conditions.append(
            'DBT_INTERNAL_DEST.' ~ quoted_col ~
            ' IS DISTINCT FROM EXCLUDED.' ~ quoted_col
        ) %}

        {% do update_statements.append(
            quoted_col ~ ' = EXCLUDED.' ~ quoted_col
        ) %}
    {% endfor %}

    {% set quoted_keys = [] %}
    {% for key in unique_key %}
        {% do quoted_keys.append(adapter.quote(key)) %}
    {% endfor %}

    INSERT INTO {{ target_relation }} AS DBT_INTERNAL_DEST (
        {{ quoted_columns | join(', ') }}
    )

    SELECT
        {{ quoted_columns | join(', ') }}
    FROM {{ temp_relation }}

    ON CONFLICT ({{ quoted_keys | join(', ') }})

    DO UPDATE SET
        {{ update_statements | join(', ') }},
        date_modified = CURRENT_TIMESTAMP

    WHERE
        {{ comparison_conditions | join(' OR ') }}

{% endmacro %}
