
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='person_id',
        on_schema_change='sync_all_columns',
        merge_exclude_columns=['date_created']
    )
}}

{% set unique_keys = get_unique_keys() %}
{% set columns = get_incremental_columns(unique_keys) %}

WITH SOURCE_DATA AS (
    SELECT
        PERSON_ID,
        PERSON_FIRST_NAME,
        PERSON_LAST_NAME,
        DATE_EXTRACTED,
        DATE_MODIFIED
    FROM {{ref('person')}}
)

SELECT
    src.PERSON_ID,
    src.PERSON_FIRST_NAME,
    src.PERSON_LAST_NAME,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA AS src

{{ scd1_join(unique_keys=unique_keys) }}
