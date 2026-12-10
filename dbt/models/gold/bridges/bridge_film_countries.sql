
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key=['film_id', 'country_id'],
        on_schema_change='sync_all_columns',
        merge_exclude_columns=['date_created']
    )
}}

{% set unique_keys = get_unique_keys() %}
{% set columns = get_incremental_columns(unique_keys) %}

WITH FC AS (
    SELECT
        FILM_ID,
        COUNTRY_ID,
        DATE_EXTRACTED,
        DATE_MODIFIED
    FROM 
        {{ ref('bronze_filmcountries') }}
),
FC_AGG AS (
    SELECT
        FILM_ID,
        COUNT(DISTINCT COUNTRY_ID) AS COUNTRY_COUNT
    FROM FC
    GROUP BY FILM_ID
), 
SOURCE_DATA AS (
SELECT
    FC.FILM_ID,
    FC.COUNTRY_ID,
    1.0/FC_AGG.COUNTRY_COUNT AS COUNTRY_WEIGHT,
    FC.DATE_EXTRACTED,
    FC.DATE_MODIFIED
FROM FC
JOIN FC_AGG 
    ON FC.FILM_ID = FC_AGG.FILM_ID
)

SELECT
    src.FILM_ID,
    src.COUNTRY_ID,
    src.COUNTRY_WEIGHT,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns, source_alias='src', target_alias='tgt') }}

FROM SOURCE_DATA AS src

{{ scd1_join(unique_keys=unique_keys) }}