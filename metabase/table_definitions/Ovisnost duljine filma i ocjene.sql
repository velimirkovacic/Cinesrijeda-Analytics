SELECT
    TIMESTAMP '1111-1-1'
        + (f.film_length_minutes * INTERVAL '1 minute') AS film_timestamp,
    average_rating AS Cineprosjek,
    f.film_title AS "Naziv filma"
FROM gold.fact_projection proj
JOIN gold.dim_person per
    ON per.person_id = proj.proposer_id
JOIN gold.dim_film f
    ON proj.film_id = f.film_id
WHERE 1 = 1
    [[AND per.person_first_name || ' ' || per.person_last_name = {{person}}]]
    [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}}]]
    AND film_format IN ('M', 'L');