WITH source AS (
    SELECT
        CASE
            WHEN film_title_spoken IS TRUE THEN 'da'
            WHEN film_title_spoken IS FALSE THEN 'ne'
            ELSE 'nepoznato'
        END AS film_title_spoken,
        AVG(average_Rating) rating
    FROM gold.fact_projection proj
    JOIN gold.dim_person per
        ON per.person_id = proj.proposer_id
    JOIN gold.dim_film f
        ON proj.film_id = f.film_id
    WHERE 1 = 1
        [[AND per.person_first_name || ' ' || per.person_last_name = {{person}}]]
        [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
        AND film_format IN ('M', 'L')
        AND film_title_spoken IS NOT NULL
        AND average_Rating IS NOT NULL
    GROUP BY
        film_title_spoken
)

SELECT
    *
FROM source;