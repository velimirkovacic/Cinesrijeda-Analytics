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

WITH AVERAGE_USER_RATING AS (
    SELECT
        FILM_ID,
        AVG(RATING_VALUE) AS AVERAGE_RATING,
        AVG(
            CASE 
            WHEN RATER_ID <> 4 THEN RATING_VALUE --ID = 4 is MLD
            ELSE NULL
            END
        ) AS AVERAGE_RATING_EXCLUDING_MEDO,
        VAR_POP(RATING_VALUE) AS RATING_VARIANCE,
        STDDEV_POP(RATING_VALUE) AS RATING_STDDEV,
        COALESCE(COUNT(DISTINCT RATER_ID), 0) AS RATER_COUNT,
        MIN(RATING_VALUE) AS MIN_RATING,
        MAX(RATING_VALUE) AS MAX_RATING,
        PERCENTILE_CONT(0.5) WITHIN GROUP(ORDER BY RATING_VALUE) AS MEDIAN_RATING,
        MAX(RATING_VALUE) - MIN(RATING_VALUE) AS RATING_RANGE
    FROM {{ ref('rating') }}
    WHERE RATER_ID > 0
    GROUP BY FILM_ID
),
EXTERNAL_RATING AS (
    SELECT
        FILM_ID,
        AVG(RATING_VALUE) AS EXTERNAL_RATING
    FROM {{ ref('rating') }}
    WHERE RATER_ID < 0 AND RATER_ID <> -99
    GROUP BY FILM_ID
),
PROPOSER_RATING AS (
    SELECT
        RAT.FILM_ID,
        RAT.RATING_VALUE AS PROPOSER_RATING_VALUE
    FROM {{ ref('projection') }} PROJ
    JOIN {{ ref('person') }} PER
        ON PROJ.PROPOSER_ID = PER.PERSON_ID
    JOIN {{ ref('rating') }} RAT
        ON PROJ.FILM_ID = RAT.FILM_ID
        AND PER.PERSON_ID = RAT.RATER_ID
    WHERE RAT.RATER_ID > 0
),

SOURCE_DATA AS (
    SELECT
        PROJ.FILM_ID,
        PROJ.PROPOSER_ID,
        PROJ.THEME_ID,
        PROJ.PROJECTION_DATE,
        FILM.FILM_ORDINAL_NUMBER AS PROJECTION_ORDINAL_NUMBER,
        TO_CHAR(PROJ.PROJECTION_DATE, 'YYYYMM') AS PERIOD_ID,
        AVG.AVERAGE_RATING,
        AVG.AVERAGE_RATING_EXCLUDING_MEDO,
        AVG.RATING_VARIANCE,
        AVG.RATING_STDDEV,
        AVG.MEDIAN_RATING,
        AVG.RATER_COUNT,
        AVG.MIN_RATING,
        AVG.MAX_RATING,
        AVG.RATING_RANGE,
        PR.PROPOSER_RATING_VALUE,
        EXT.EXTERNAL_RATING,
        AVG.AVERAGE_RATING - EXT.EXTERNAL_RATING AS EXTERNAL_RATING_DEVIATION,
        PROJ.DATE_EXTRACTED,
        PROJ.DATE_MODIFIED
    FROM {{ ref('projection') }} PROJ
    LEFT JOIN {{ ref('film') }} FILM
        ON PROJ.FILM_ID = FILM.FILM_ID
    LEFT JOIN AVERAGE_USER_RATING AVG
        ON PROJ.FILM_ID = AVG.FILM_ID
    LEFT JOIN EXTERNAL_RATING EXT
        ON PROJ.FILM_ID = EXT.FILM_ID
    LEFT JOIN PROPOSER_RATING PR
        ON PROJ.FILM_ID = PR.FILM_ID
)

SELECT
    src.FILM_ID,
    src.PROPOSER_ID,
    src.THEME_ID,
    src.PROJECTION_DATE,
    src.PROJECTION_ORDINAL_NUMBER,
    src.PERIOD_ID,
    src.AVERAGE_RATING,
    src.AVERAGE_RATING_EXCLUDING_MEDO,
    src.RATING_VARIANCE,
    src.RATING_STDDEV,
    src.MEDIAN_RATING,
    src.RATER_COUNT,
    src.MIN_RATING,
    src.MAX_RATING,
    src.RATING_RANGE,
    src.PROPOSER_RATING_VALUE,
    src.EXTERNAL_RATING,
    src.EXTERNAL_RATING_DEVIATION,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA src

{{ scd1_join(unique_keys=unique_keys) }}
