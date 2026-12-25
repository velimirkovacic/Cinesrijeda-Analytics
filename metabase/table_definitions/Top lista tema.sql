WITH source AS (
    SELECT
        theme_name AS tema,
		CASE
            WHEN {{excludeMLD}} = 'da'
                THEN AVG(average_rating_excluding_medo)
            ELSE AVG(average_rating)
        END AS cinescore
    FROM gold.fact_projection proj
    JOIN gold.dim_theme theme
        ON proj.theme_id = theme.theme_id
    JOIN gold.dim_film film
        ON film.film_id = proj.film_id
    WHERE film.film_format IN ('L', 'M')
        AND average_rating IS NOT NULL
        [[AND (
            SUBSTR(theme.period_id, 1, 4)::int = {{year}}
            OR (
                TO_CHAR(proj.projection_date, 'yyyy')::int = {{year}}
                AND theme.period_id = '000000'
            )
        )]]
    GROUP BY
        theme_name
)

SELECT
    RANK() OVER (
        ORDER BY cinescore DESC
    ) AS cinerang,
    *
FROM source
ORDER BY
    cinescore DESC;