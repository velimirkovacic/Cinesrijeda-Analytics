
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
        PROP.ID AS PERSON_ID,
        PROP.FIRST_NAME AS PERSON_FIRST_NAME,
        PROP.LAST_NAME AS PERSON_LAST_NAME,
        PROP.DATE_EXTRACTED
    FROM {{ ref('bronze_proposers') }} PROP
    JOIN {{ ref('bronze_users') }} USR
        ON PROP.USER_ID = USR.ID

    UNION ALL

    SELECT
        -99 AS PERSON_ID,
        'N/A' AS PERSON_FIRST_NAME,
        'N/A' AS PERSON_LAST_NAME,
        NULL AS DATE_EXTRACTED

    UNION ALL

    SELECT
        -2 AS PERSON_ID,
        'IMDB' AS PERSON_FIRST_NAME,
        '' AS PERSON_LAST_NAME,
        NULL AS DATE_EXTRACTED

    UNION ALL

    SELECT
        -1 AS PERSON_ID,
        'Letterboxd' AS PERSON_FIRST_NAME,
        '' AS PERSON_LAST_NAME,
        NULL AS DATE_EXTRACTED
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
