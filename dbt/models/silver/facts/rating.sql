{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key=['film_id', 'rater_id'],
        on_schema_change='sync_all_columns',
        merge_exclude_columns=['date_created']
    )
}}

{% set unique_keys = get_unique_keys() %}
{% set columns = get_incremental_columns(unique_keys) %}

WITH SOURCE_DATA AS (
    SELECT
        COALESCE(FILM_ID, -99) AS FILM_ID,
        COALESCE(RATER_ID, -99) AS RATER_ID,
        RATING AS RATING_VALUE,
        DATE_EXTRACTED
    FROM {{ ref('bronze_ratings') }}

    UNION

    SELECT
        COALESCE(ID, -99) AS FILM_ID,
        -2 AS RATER_ID,
        RATING_IMDB/2 AS RATING_VALUE,
        DATE_EXTRACTED
    FROM {{ ref('bronze_films') }}
    WHERE RATING_IMDB IS NOT NULL

    UNION

    SELECT
        COALESCE(ID, -99) AS FILM_ID,
        -1 AS RATER_ID,
        RATING_LETTERBOXD AS RATING_VALUE,
        DATE_EXTRACTED
    FROM {{ ref('bronze_films') }}
    WHERE RATING_LETTERBOXD IS NOT NULL
)

SELECT
    src.FILM_ID,
    src.RATER_ID,
    src.RATING_VALUE,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA src

{{ scd1_join(unique_keys=unique_keys) }}