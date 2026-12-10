WITH source AS (
    SELECT
        RANK() OVER (
            ORDER BY average_rating DESC
        ) AS cinerang,
        film_title AS film,
        average_rating AS cinescore,
        p.person_first_name || ' ' || p.person_last_name AS proposer
    FROM gold.fact_projection proj
    JOIN gold.dim_film film
        ON proj.film_id = film.film_id
    JOIN gold.dim_person p
        ON proj.proposer_id = p.person_id
    WHERE film_format IN ('L', 'M')
        AND average_rating IS NOT NULL
        [[AND TO_CHAR(projection_date, 'YYYY')::int = {{year}}]]
    ORDER BY
        average_rating DESC,
        film_title
)

SELECT
    cinerang,
    film,
    cinescore
FROM source
WHERE 1 = 1
    [[AND proposer = {{person}}]];