WITH source AS (
    SELECT
        film_title AS film,
        CASE
            WHEN {{excludeMLD}} = 'da'
                THEN average_rating_excluding_medo
            ELSE average_rating
        END AS cinescore,
        p.person_first_name || ' ' || p.person_last_name AS proposer
    FROM gold.fact_projection proj
    JOIN gold.dim_film film
        ON proj.film_id = film.film_id
    JOIN gold.dim_person p
        ON proj.proposer_id = p.person_id
    WHERE film_format IN ('L', 'M')
        AND average_rating IS NOT NULL
        [[AND TO_CHAR(projection_date, 'YYYY')::int = {{year}}]]
),
ranked AS (
    SELECT
        RANK() OVER (
            ORDER BY cinescore DESC
        ) AS cinerang,
        film,
        cinescore,
		proposer
    FROM source
)
SELECT
	cinerang,
	film,
	cinescore
FROM ranked
[[WHERE proposer = {{proposer}}]]
ORDER BY cinescore DESC, film
;