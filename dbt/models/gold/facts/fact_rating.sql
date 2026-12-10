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
        RAT.FILM_ID,
        RAT.RATER_ID,
        RAT.RATING_VALUE,
        ROUND(RAT.RATING_VALUE * 2) / 2.0 AS STAR_RATING,
        RAT.RATER_ID < 0 AS IS_EXTERNAL_RATING,
        CASE 
            WHEN RAT.RATER_ID = STATS.PROPOSER_ID THEN TRUE
            ELSE FALSE
        END AS IS_PROPOSER_RATING,
        RAT.RATING_VALUE - STATS.AVERAGE_RATING
            AS RATER_VS_COMMUNITY_DEVIATION,
        CASE 
            WHEN STATS.EXTERNAL_RATING IS NOT NULL AND NOT RAT.RATER_ID < 0 THEN RAT.RATING_VALUE - STATS.EXTERNAL_RATING 
            ELSE NULL 
        END AS RATER_VS_EXTERNAL_DEVIATION,
        RAT.DATE_EXTRACTED,
        RAT.DATE_MODIFIED
    FROM {{ ref('rating') }} RAT
    LEFT JOIN {{ ref('fact_projection') }} STATS
        ON RAT.FILM_ID = STATS.FILM_ID
)

SELECT
    src.FILM_ID,
    src.RATER_ID,
    src.RATING_VALUE,
    src.STAR_RATING,
    src.IS_EXTERNAL_RATING,
    src.IS_PROPOSER_RATING,
    src.RATER_VS_COMMUNITY_DEVIATION,
    src.RATER_VS_EXTERNAL_DEVIATION,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA src

{{ scd1_join(unique_keys=unique_keys) }}