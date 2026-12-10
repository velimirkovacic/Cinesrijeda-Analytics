WITH
  SOURCE AS (
    SELECT
      star_rating,
	  COUNT(*) AS cnt
    FROM
      gold.fact_rating r
      JOIN gold.fact_projection proj ON r.film_id = proj.film_id
      JOIN gold.dim_person p ON r.rater_id = p.person_id
      JOIN gold.dim_person p2 ON proj.proposer_id = p2.person_id
      JOIN gold.dim_film f ON f.film_id = r.film_id
    WHERE
      is_external_rating IS FALSE
      AND film_format IN ('M', 'L') [[AND (p.person_first_name || ' ' || p.person_last_name) = {{rater_name}} ]] [[AND (p2.person_first_name || ' ' || p2.person_last_name) = {{proposer_name}} ]] [[AND TO_CHAR(proj.projection_date, 'YYYY')::int = {{year}} ]]
	  GROUP BY star_rating
  ),
  ratings AS (
    SELECT
      0.5 AS star_rating_default
    UNION ALL
    SELECT
      1
    UNION ALL
    SELECT
      1.5
    UNION ALL
    SELECT
      2
    UNION ALL
    SELECT
      2.5
    UNION ALL
    SELECT
      3
    UNION ALL
    SELECT
      3.5
    UNION ALL
    SELECT
      4
    UNION ALL
    SELECT
      4.5
    UNION ALL
    SELECT
      5
  )
SELECT
  CASE
    WHEN star_rating_default = 0.5 THEN '☆'
    WHEN star_rating_default = 1 THEN '★'
    WHEN star_rating_default = 1.5 THEN '★☆'
    WHEN star_rating_default = 2 THEN '★★'
    WHEN star_rating_default = 2.5 THEN '★★☆'
    WHEN star_rating_default = 3 THEN '★★★'
    WHEN star_rating_default = 3.5 THEN '★★★☆'
    WHEN star_rating_default = 4 THEN '★★★★'
    WHEN star_rating_default = 4.5 THEN '★★★★☆'
    WHEN star_rating_default = 5 THEN '★★★★★'
  END AS star_rating2,
  COALESCE(source.cnt, 0) AS cnt
FROM ratings
LEFT JOIN SOURCE
	ON source.star_rating = ratings.star_rating_default
ORDER BY
  star_rating_default;