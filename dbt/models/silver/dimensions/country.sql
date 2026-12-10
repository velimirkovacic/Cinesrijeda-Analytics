
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='country_id',
        on_schema_change='sync_all_columns',
        merge_exclude_columns=['date_created']
    )
}}

{% set unique_keys = get_unique_keys() %}
{% set columns = get_incremental_columns(unique_keys) %}

WITH SOURCE_DATA AS (
    SELECT
        ID AS COUNTRY_ID,
        NAME AS COUNTRY_NAME,
        DATE_EXTRACTED
    FROM {{ ref('bronze_countries') }}

    UNION ALL

    SELECT
        -99 AS COUNTRY_ID,
        'N/A' AS COUNTRY_NAME,
        NULL AS DATE_EXTRACTED
)

SELECT
    src.COUNTRY_ID,
    src.COUNTRY_NAME,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA AS src

{{ scd1_join(unique_keys=unique_keys) }}
