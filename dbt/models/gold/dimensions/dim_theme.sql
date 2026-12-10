
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='theme_id',
        on_schema_change='sync_all_columns',
        merge_exclude_columns=['date_created']
    )
}}

{% set unique_keys = get_unique_keys() %}
{% set columns = get_incremental_columns(unique_keys) %}

WITH SOURCE_DATA AS (
    SELECT
        THEME_ID,
        THEME_NAME,
        PERIOD_ID,
        THEME_DESCRIPTION,
        DATE_EXTRACTED,
        DATE_MODIFIED
    FROM {{ ref('theme') }}
)

SELECT
    src.THEME_ID,
    src.THEME_NAME,
    src.PERIOD_ID,
    src.THEME_DESCRIPTION,
    src.DATE_EXTRACTED,
    CURRENT_TIMESTAMP AS DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA AS src

{{ scd1_join(unique_keys=unique_keys) }}
