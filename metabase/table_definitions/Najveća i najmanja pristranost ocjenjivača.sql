WITH rater_bias AS (
    SELECT
        proposer_id,
        rater_id,
        AVG(rater_vs_community_deviation) AS avg_bias
    FROM gold.fact_rating r
    JOIN gold.fact_projection p
        ON r.film_id = p.film_id
    JOIN gold.dim_film f
        ON r.film_id = f.film_id
    WHERE f.film_format IN ('M', 'L')
        AND proposer_id <> rater_id
        AND is_external_rating IS FALSE
    GROUP BY
        proposer_id,
        rater_id
),

pos_step1 AS (
    SELECT
        proposer_id AS proposer_id,
        rater_id AS most_pos_bias_rater_id,
        ROW_NUMBER() OVER (
            PARTITION BY proposer_id
            ORDER BY avg_bias DESC
        ) AS rnk
    FROM rater_bias
),

neg_step1 AS (
    SELECT
        proposer_id AS proposer_id,
        rater_id AS most_neg_bias_rater_id,
        ROW_NUMBER() OVER (
            PARTITION BY proposer_id
            ORDER BY avg_bias ASC
        ) AS rnk
    FROM rater_bias
),

pos AS (
    SELECT
        proposer_id,
        most_pos_bias_rater_id
    FROM pos_step1
    WHERE rnk = 1
),

neg AS (
    SELECT
        proposer_id,
        most_neg_bias_rater_id
    FROM neg_step1
    WHERE rnk = 1
),

pos_neg AS (
    SELECT
        pos.proposer_id,
        most_pos_bias_rater_id,
        most_neg_bias_rater_id
    FROM pos
    JOIN neg
        ON pos.proposer_id = neg.proposer_id
)

SELECT
    p.person_first_name || ' ' || p.person_last_name AS proposer,
    p_pos.person_first_name || ' ' || p_pos.person_last_name AS most_positive_bias_rater,
    p_neg.person_first_name || ' ' || p_neg.person_last_name AS most_negative_bias_rater
FROM pos_neg pn
JOIN gold.dim_person p
    ON pn.proposer_id = p.person_id
JOIN gold.dim_person p_pos
    ON pn.most_pos_bias_rater_id = p_pos.person_id
JOIN gold.dim_person p_neg
    ON pn.most_neg_bias_rater_id = p_neg.person_id
ORDER BY
    proposer;