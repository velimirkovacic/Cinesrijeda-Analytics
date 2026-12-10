
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='film_id',
        on_schema_change='sync_all_columns',
        merge_exclude_columns=['date_created']
    )
}}

{% set unique_keys = get_unique_keys() %}
{% set columns = get_incremental_columns(unique_keys) %}

WITH SOURCE_DATA AS (
    SELECT
        ID AS FILM_ID,
        NAME_CROATIAN AS FILM_TITLE,
        NAME_ORIGINAL AS FILM_ORIGINAL_TITLE,
        DIRECTOR AS FILM_DIRECTOR,
        RELEASE_YEAR AS FILM_RELEASE_YEAR,
        LENGTH_MINUTES AS FILM_LENGTH_MINUTES,
        CASE
            WHEN LENGTH_MINUTES <= 40 THEN 'S'
            WHEN LENGTH_MINUTES > 40 AND LENGTH_MINUTES <= 60 THEN 'M'
            WHEN LENGTH_MINUTES > 60 THEN 'L'
            ELSE '-99'
        END AS FILM_FORMAT,
        TITLE_SPOKEN AS FILM_TITLE_SPOKEN,
        ORDINAL_NUMBER AS FILM_ORDINAL_NUMBER,
        DATE_EXTRACTED
    FROM {{ ref('bronze_films') }} 

    UNION ALL

    SELECT
        -99 AS FILM_ID,
        'N/A' AS FILM_TITLE,
        'N/A' AS FILM_ORIGINAL_TITLE,
        'N/A' AS FILM_DIRECTOR,
        -99 AS FILM_RELEASE_YEAR,
        0 AS FILM_LENGTH_MINUTES,
        'N/A' AS FILM_FORMAT,
        NULL AS FILM_TITLE_SPOKEN,
        -99 AS FILM_ORDINAL_NUMBER,
        NULL AS DATE_EXTRACTED
)

SELECT
    src.FILM_ID,
    src.FILM_TITLE,
    src.FILM_ORIGINAL_TITLE,
    src.FILM_DIRECTOR,
    src.FILM_RELEASE_YEAR,
    src.FILM_LENGTH_MINUTES,
    src.FILM_FORMAT,
    src.FILM_TITLE_SPOKEN,
    src.FILM_ORDINAL_NUMBER,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA AS src

{{ scd1_join(unique_keys=unique_keys) }}
