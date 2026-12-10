WITH countries AS (
    SELECT
        fc.film_id,
        ARRAY_TO_STRING(
            ARRAY_AGG(
                DISTINCT country.country_name
                ORDER BY country.country_name
            ),
            ', '
        ) AS countries,
        ARRAY_AGG(
            DISTINCT country.country_name
            ORDER BY country.country_name
        ) AS countries_array
    FROM gold.bridge_film_countries fc
    JOIN gold.dim_country country
        ON fc.country_id = country.country_id
    GROUP BY
        fc.film_id
),

ratings AS (
    SELECT
        rat.film_id,
        MAX(rat.rating_value) FILTER (
            WHERE rat.rater_id = -2
        ) AS "Ocjena IMDB",
        MAX(rat.rating_value) FILTER (
            WHERE rat.rater_id = -1
        ) AS "Ocjena Letterboxd",
        MAX(rat.rating_value) FILTER (
            WHERE rat.rater_id = 1
        ) AS "Ocjena Velimir",
        MAX(rat.rating_value) FILTER (
            WHERE rat.rater_id = 2
        ) AS "Ocjena Jakša",
        MAX(rat.rating_value) FILTER (
            WHERE rat.rater_id = 3
        ) AS "Ocjena Perković",
        MAX(rat.rating_value) FILTER (
            WHERE rat.rater_id = 4
        ) AS "Ocjena Medo",
        MAX(rat.rating_value) FILTER (
            WHERE rat.rater_id = 5
        ) AS "Ocjena Kej",
        MAX(rat.rating_value) FILTER (
            WHERE rat.rater_id = 6
        ) AS "Ocjena Krčadinac"
    FROM gold.fact_rating rat
    GROUP BY
        rat.film_id
),

final AS (
    SELECT
        film.film_id,
        film.film_title,
        proj.projection_ordinal_number,
        film.film_release_year,
        film.film_director,
        CASE
            WHEN film.film_format = 'L' THEN 'dugometražni'
            WHEN film.film_format = 'M' THEN 'srednjemetražni'
            WHEN film.film_format = 'S' THEN 'kratkometražni'
        END AS film_format_new,
        CASE
            WHEN film.film_title_spoken IS TRUE THEN 'da'
            WHEN film.film_title_spoken IS FALSE THEN 'ne'
            ELSE 'nepoznato'
        END AS film_title_spoken,
        countries.countries,
        film.film_length_minutes,
        p.person_first_name || ' ' || p.person_last_name AS proposer,
        proj.projection_date,
        thm.theme_name,
        ratings."Ocjena IMDB",
        ratings."Ocjena Letterboxd",
        ratings."Ocjena Velimir",
        ratings."Ocjena Jakša",
        ratings."Ocjena Perković",
        ratings."Ocjena Medo",
        ratings."Ocjena Kej",
        ratings."Ocjena Krčadinac",
        proj.average_rating,
        proj.rating_variance,
        proj.external_rating,
        rat.rater_vs_community_deviation,
        proj.average_rating - ratings."Ocjena IMDB" AS imdb_vs_community_deviation,
        proj.average_rating - ratings."Ocjena Letterboxd" AS letterboxd_vs_community_deviation,
        countries_array
    FROM gold.fact_projection proj
    JOIN gold.dim_film film
        ON proj.film_id = film.film_id
    JOIN gold.dim_person p
        ON proj.proposer_id = p.person_id
    LEFT JOIN countries
        ON proj.film_id = countries.film_id
    JOIN gold.dim_theme thm
        ON proj.theme_id = thm.theme_id
    LEFT JOIN ratings
        ON proj.film_id = ratings.film_id
    LEFT JOIN gold.fact_rating rat
        ON proj.film_id = rat.film_id
        AND rat.is_proposer_rating
    WHERE 1 = 1
        [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
)

SELECT
    *
FROM final
WHERE 1 = 1
    [[AND film_title = {{title}}]]
    [[AND film_format_new = {{film_format}}]]
    [[AND EXISTS (
        SELECT 1
        FROM gold.bridge_film_countries fc_filter
        JOIN gold.dim_country country_filter
            ON fc_filter.country_id = country_filter.country_id
        WHERE fc_filter.film_id = final.film_id
            AND country_filter.country_name IN ({{country}})
    )]]
    [[AND proposer = {{proposer}}]]
    [[AND theme_name = {{theme}}]]
    [[AND film_title_spoken = {{film_title_spoken}}]]
ORDER BY
    projection_ordinal_number ASC;