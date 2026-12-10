{% macro scd1_join(unique_keys, target_relation=this, source_alias='src', target_alias='tgt') %}

    {% if is_incremental() %}

        LEFT JOIN {{ target_relation }} AS {{ target_alias }}
            ON
            {% for key in unique_keys %}
                {% if not loop.first %} AND {% endif %}
                    {{ source_alias }}.{{ adapter.quote(key) }}
                    =
                    {{ target_alias }}.{{ adapter.quote(key) }}
            {% endfor %}

    {% endif %}

{% endmacro %}