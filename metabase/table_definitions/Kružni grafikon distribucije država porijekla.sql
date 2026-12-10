SELECT
    country_name AS "Država",
    SUM(country_weight) stake
FROM gold.fact_projection proj
JOIN gold.dim_person per
    ON per.person_id = proj.proposer_id
JOIN gold.bridge_film_countries fc
    ON proj.film_id = fc.film_id
JOIN gold.dim_country cn
    ON fc.country_id = cn.country_id
JOIN gold.dim_film f
    ON proj.film_id = f.film_id
WHERE 1 = 1
    [[AND per.person_first_name || ' ' || per.person_last_name = {{person}}]]
    [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
    AND average_rating IS NOT NULL
    AND film_format IN ('M', 'L')
GROUP BY
    country_name;