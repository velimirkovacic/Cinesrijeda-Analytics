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
        FILM_ID,
        FILM_TITLE,
        FILM_ORIGINAL_TITLE,
        FILM_DIRECTOR,
        FILM_RELEASE_YEAR,
        FILM_LENGTH_MINUTES,
        FILM_FORMAT,
        FILM_TITLE_SPOKEN,
        FILM_ORDINAL_NUMBER,
        DATE_EXTRACTED,
        DATE_MODIFIED
    FROM {{ ref('film') }}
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
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns)}}

FROM SOURCE_DATA AS src

{{ scd1_join(unique_keys=unique_keys) }}