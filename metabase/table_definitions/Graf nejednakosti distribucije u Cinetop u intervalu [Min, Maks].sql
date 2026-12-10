WITH actual_step1 AS (
    SELECT
        RANK() OVER (
            ORDER BY average_rating DESC
        ) AS cinerang,
        proj.proposer_id
    FROM gold.fact_projection proj
    JOIN gold.dim_film film
        ON proj.film_id = film.film_id
    WHERE film_format IN ('L', 'M')
        AND average_rating IS NOT NULL
        [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
        --group by proposer
    ORDER BY
        average_rating DESC,
        film_title
),

total AS (
    SELECT
        COUNT(*) AS cnt
    FROM gold.fact_projection proj
    JOIN gold.dim_film film
        ON proj.film_id = film.film_id
    WHERE 1 = 1
        [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
        AND film_format IN ('L', 'M')
        AND average_rating IS NOT NULL
),

actual AS (
    SELECT
        proposer_id,
        COUNT(*) AS actual_amount
    FROM actual_step1
    JOIN total
        ON 1 = 1
    WHERE 1 = 1
        [[AND cinerang >= GREATEST({{minn}}, 0)]]
        [[AND cinerang <= LEAST({{maks}}, total.cnt)]]
    GROUP BY proposer_id
),

forecast AS (
    SELECT
        COUNT(*) * 1.0 / total.cnt
        [[* (LEAST({{maks}}, total.cnt) - GREATEST({{minn}}, 0))]] AS forecast_amount,
        proposer_id
    FROM gold.fact_projection proj
    JOIN gold.dim_film film
        ON proj.film_id = film.film_id
    JOIN total
        ON 1 = 1
    WHERE 1 = 1
        [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
        AND film_format IN ('L', 'M')
        AND average_rating IS NOT NULL
    GROUP BY
        proposer_id,
        total.cnt
)

SELECT
    p.person_first_name || ' ' || p.person_last_name AS proposer,
    COALESCE(actual.actual_amount, 0) AS actual_amount,
    forecast.forecast_amount
FROM forecast
LEFT JOIN actual
    ON actual.proposer_id = forecast.proposer_id
JOIN gold.dim_person p
    ON p.person_id = forecast.proposer_id
ORDER BY
    COALESCE(actual.actual_amount, 0) ASC;