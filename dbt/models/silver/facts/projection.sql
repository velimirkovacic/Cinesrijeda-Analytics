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
        COALESCE(FILM_ID, -99) AS FILM_ID,
        COALESCE(PROPOSER_ID, -99) AS PROPOSER_ID,
        COALESCE(THEME_ID, -99) AS THEME_ID,
        DATE_WATCHED AS PROJECTION_DATE,
        DATE_EXTRACTED,
        CURRENT_TIMESTAMP AS DATE_CREATED
    FROM {{ ref('bronze_propositions') }}
)

SELECT
    src.FILM_ID,
    src.PROPOSER_ID,
    src.THEME_ID,
    src.PROJECTION_DATE,
    src.DATE_EXTRACTED,
    src.DATE_CREATED,
    {{ generate_date_modified(unique_keys=unique_keys, columns=columns) }}

FROM SOURCE_DATA src

{{ scd1_join(unique_keys=unique_keys) }}