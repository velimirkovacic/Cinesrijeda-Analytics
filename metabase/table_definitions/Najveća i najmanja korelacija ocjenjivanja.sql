WITH sim_step1 AS (
    SELECT
        rater1_id AS rater_id,
        rater2_id AS most_simmilar_rater_id,
        ROW_NUMBER() OVER (
            PARTITION BY rater1_id
            ORDER BY correlation_value DESC
        ) AS rnk
    FROM gold.fact_rating_correlation
    WHERE rater1_id <> rater2_id
),

sim AS (
    SELECT
        rater_id,
        most_simmilar_rater_id
    FROM sim_step1
    WHERE rnk = 1
),

dif_step1 AS (
    SELECT
        rater1_id AS rater_id,
        rater2_id AS most_different_rater_id,
        ROW_NUMBER() OVER (
            PARTITION BY rater1_id
            ORDER BY correlation_value ASC
        ) AS rnk
    FROM gold.fact_rating_correlation
    WHERE rater1_id <> rater2_id
),

dif AS (
    SELECT
        rater_id,
        most_different_rater_id
    FROM dif_step1
    WHERE rnk = 1
),

sim_dif AS (
    SELECT
        sim.rater_id,
        most_simmilar_rater_id,
        most_different_rater_id
    FROM sim
    JOIN dif
        ON sim.rater_id = dif.rater_id
)

SELECT
    p.person_first_name || ' ' || p.person_last_name AS rater,
    p_sim.person_first_name || ' ' || p_sim.person_last_name AS most_simmilar_rater,
    p_dif.person_first_name || ' ' || p_dif.person_last_name AS most_different_rater
FROM sim_dif sd
JOIN gold.dim_person p
    ON sd.rater_id = p.person_id
JOIN gold.dim_person p_sim
    ON sd.most_simmilar_rater_id = p_sim.person_id
JOIN gold.dim_person p_dif
    ON sd.most_different_rater_id = p_dif.person_id
ORDER BY
    rater;