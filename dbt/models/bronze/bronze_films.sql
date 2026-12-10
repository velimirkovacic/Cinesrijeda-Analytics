
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key="id",
        on_schema_change='sync_all_columns',
        merge_exclude_columns=['date_created']
    )
}}

{% set unique_keys = get_unique_keys() %}
{% set columns = get_incremental_columns(unique_keys) %}

SELECT
    src.ID,
    src.ORDINAL_NUMBER,
    src.NAME_CROATIAN,
    src.NAME_ORIGINAL,
    src.DIRECTOR,
    src.SHORT_FILM,
    src.TITLE_SPOKEN,
    src.RELEASE_YEAR,
    src.LENGTH_MINUTES,
    src.RATING_IMDB,
    src.RATING_LETTERBOXD,
    src.POSTER,
    src._extracted_at AS DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}


FROM {{ source('raw', 'data_film') }} AS src

{{ scd1_join(unique_keys=unique_keys) }}
