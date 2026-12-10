
{% macro generate_date_modified(unique_keys, columns, source_alias='src', target_alias='tgt') %}

    {% if is_incremental() %}

        CASE
            WHEN {{ target_alias }}.{{ adapter.quote(unique_keys[0]) }} IS NULL
                THEN NULL::TIMESTAMPTZ

            WHEN md5(ROW(
                {% for col in columns %}
                    {{ source_alias }}.{{ adapter.quote(col) }}{% if not loop.last %}, {% endif %}
                {% endfor %}
            )::text)
            IS NOT DISTINCT FROM
            md5(ROW(
                {% for col in columns %}
                    {{ target_alias }}.{{ adapter.quote(col) }}{% if not loop.last %}, {% endif %}
                {% endfor %}
            )::text)
                THEN {{ target_alias }}.date_modified

            ELSE CURRENT_TIMESTAMP
        END AS DATE_MODIFIED

    {% else %}

        NULL::TIMESTAMPTZ AS DATE_MODIFIED

    {% endif %}

{% endmacro %}
