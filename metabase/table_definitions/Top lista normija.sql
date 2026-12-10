WITH normietable AS (
    SELECT
        p.person_first_name || ' ' || p.person_last_name AS person_name,
        SQRT(AVG(POWER(r.rater_vs_external_deviation, 2))) AS normiescore
    FROM gold.fact_rating r
    JOIN gold.dim_person p
        ON r.rater_id = p.person_id
    JOIN gold.dim_film f
        ON r.film_id = f.film_id
    JOIN gold.fact_projection proj
        ON proj.film_id = r.film_id
    WHERE r.is_external_rating = FALSE
        AND r.rater_id > 0
        AND r.rater_vs_external_deviation IS NOT NULL
        AND f.film_format = 'L'
        [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
    GROUP BY
        p.person_id,
        p.person_first_name,
        p.person_last_name
)

SELECT
    RANK() OVER (
        ORDER BY normiescore
    ) AS Normierang,
    person_name AS Normie,
    normiescore AS Normiescore
FROM normietable
ORDER BY
    normiescore ASC;