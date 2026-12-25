WITH source AS (
    SELECT
        person_first_name || ' ' || person_last_name AS predlagatelj,
        AVG(
            CASE
                WHEN {{excludeMLD}} = 'da'
                    THEN average_rating_excluding_medo
                ELSE average_rating
            END
        ) AS cinescore
    FROM gold.fact_projection proj
    JOIN gold.dim_person per
        ON per.person_id = proj.proposer_id
    JOIN gold.dim_film film
        ON film.film_id = proj.film_id
    WHERE film.film_format IN ('L', 'M')
        AND average_rating IS NOT NULL
        [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
    GROUP BY
        person_id,
        person_first_name,
        person_last_name
),
ranked AS (
    SELECT
        RANK() OVER (ORDER BY cinescore DESC) AS cinerang,
        predlagatelj,
        cinescore
    FROM source
)
SELECT
    cinerang,
    predlagatelj,
    cinescore
FROM ranked
ORDER BY cinescore DESC, predlagatelj;