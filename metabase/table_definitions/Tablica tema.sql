SELECT
    theme_name,
    CASE SUBSTRING(period_id, 5, 2)::INT
        WHEN 1 THEN 'siječanj'
        WHEN 2 THEN 'veljača'
        WHEN 3 THEN 'ožujak'
        WHEN 4 THEN 'travanj'
        WHEN 5 THEN 'svibanj'
        WHEN 6 THEN 'lipanj'
        WHEN 7 THEN 'srpanj'
        WHEN 8 THEN 'kolovoz'
        WHEN 9 THEN 'rujan'
        WHEN 10 THEN 'listopad'
        WHEN 11 THEN 'studeni'
        WHEN 12 THEN 'prosinac'
    END AS month,
    CASE
        WHEN SUBSTRING(period_id, 1, 4) = '0000' THEN NULL
        ELSE SUBSTRING(period_id, 1, 4)
    END AS year,
    theme_description
FROM gold.dim_theme
WHERE 1 = 1
    [[AND SUBSTRING(period_id, 1, 4) = '0000' OR SUBSTRING(period_id, 1, 4)::int = {{year}}]]
ORDER BY
    period_id::int;