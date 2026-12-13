-- The best-rated finished TV series, by the combined score of every site that rates them.
--
-- The score is not weighted by how many people voted, so an unaired sequel rated by a handful of
-- fans can sit at 10. Requiring a finished show listed on at least six sites keeps the list to
-- things that have actually been watched.
SELECT
    title,
    year,
    episodes,
    round(score_arithmetic_geometric_mean, 2) AS score,
    length(sources) AS sites,
    arrayStringConcat(studios, ', ') AS studios
FROM anime_offline_database
WHERE type = 'TV' AND status = 'FINISHED' AND length(sources) >= 6
ORDER BY score_arithmetic_geometric_mean DESC
LIMIT 1000;
