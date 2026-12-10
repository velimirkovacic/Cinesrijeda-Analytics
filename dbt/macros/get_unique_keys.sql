
{% macro get_unique_keys() %}

    {% set unique_key = config.get('unique_key') %}

    {% if unique_key is string %}
        {% set unique_keys = [unique_key] %}
    {% else %}
        {% set unique_keys = unique_key or [] %}
    {% endif %}

    {{ return(unique_keys) }}

{% endmacro %}
