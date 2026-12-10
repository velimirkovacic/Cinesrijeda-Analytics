{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key=['rater1_id', 'rater2_id'],
        on_schema_change='sync_all_columns',
        merge_exclude_columns=['date_created']
    )
}}

{% set unique_keys = get_unique_keys() %}
{% set columns = get_incremental_columns(unique_keys) %}

WITH INTERNAL_RATINGS AS (
		SELECT
				R.*
		FROM {{ ref('fact_rating') }} R
		JOIN {{ ref('dim_film') }} F 
				ON R.FILM_ID = F.FILM_ID
		WHERE
			RATING_VALUE IS NOT NULL
			AND IS_EXTERNAL_RATING IS FALSE
			AND F.FILM_FORMAT IN ('M', 'L')
),
CROSS_JOIN AS (
    SELECT
        R1.FILM_ID,
        R1.RATER_ID AS R1,
        R1.RATING_VALUE AS V1,
        R2.RATER_ID AS R2,
        R2.RATING_VALUE AS V2,
        GREATEST(R1.DATE_EXTRACTED, R2.DATE_EXTRACTED) AS DATE_EXTRACTED,
        GREATEST(R1.DATE_MODIFIED, R2.DATE_MODIFIED) AS DATE_MODIFIED
    FROM
        INTERNAL_RATINGS R1
        JOIN INTERNAL_RATINGS R2 ON R1.FILM_ID = R2.FILM_ID
),

SOURCE_DATA AS (
    SELECT
        R1 AS RATER1_ID,
        R2 AS RATER2_ID,
        CORR(V1, V2) AS CORRELATION_VALUE,
        MAX(DATE_EXTRACTED) AS DATE_EXTRACTED,
        MAX(DATE_MODIFIED) AS DATE_MODIFIED
    FROM
        CROSS_JOIN
    GROUP BY
        R1,
        R2
) 

SELECT
    src.RATER1_ID,
    src.RATER2_ID,
    src.CORRELATION_VALUE,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA AS src

{{ scd1_join(unique_keys=unique_keys) }}