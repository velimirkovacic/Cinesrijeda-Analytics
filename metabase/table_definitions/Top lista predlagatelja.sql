WITH source AS (
    SELECT
        person_first_name || ' ' || person_last_name AS predlagatelj,
        AVG(average_rating) AS cinescore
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
)

SELECT
    RANK() OVER (
        ORDER BY cinescore DESC
    ) AS cinerang,
    *
FROM source
ORDER BY
    cinescore DESC;