WITH source AS (
    SELECT
        person_first_name || ' ' || person_last_name AS pristranik,
        AVG(rater_vs_community_deviation) AS cinebias
    FROM gold.fact_rating rating
    JOIN gold.dim_person per
        ON per.person_id = rating.rater_id
    JOIN gold.dim_film film
        ON film.film_id = rating.film_id
    JOIN gold.fact_projection proj
        ON proj.film_id = rating.film_id
    WHERE film.film_format IN ('L', 'M')
        AND rater_vs_community_deviation IS NOT NULL
        AND is_proposer_rating IS TRUE
        [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
    GROUP BY
        person_id,
        person_first_name,
        person_last_name
)

SELECT
    RANK() OVER (
        ORDER BY cinebias DESC
    ) AS cinebiasrang,
    *
FROM source
ORDER BY
    cinebias DESC;