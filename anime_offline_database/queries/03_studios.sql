-- The most prolific studios, and how their work is rated.
--
-- Studio names are as the source sites spell them and are not normalised: "toei animation" and
-- "toei animation co., ltd." are separate rows. Lower-casing is already done.
SELECT
    studio,
    count() AS anime,
    countIf(type = 'TV') AS tv_series,
    min(year) AS first_year,
    max(year) AS last_year,
    round(avgIf(score_arithmetic_geometric_mean, status = 'FINISHED'), 2) AS avg_score
FROM anime_offline_database
ARRAY JOIN studios AS studio
GROUP BY studio
ORDER BY anime DESC
LIMIT 1000;
