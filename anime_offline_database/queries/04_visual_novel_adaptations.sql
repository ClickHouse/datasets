-- Anime adapted from visual novels, and whether the anime or the game was rated higher.
--
-- A join across two datasets: VNDB links visual novels to anime by AniDB id (vndb_vn_anime and
-- vndb_anime), and anidb_ids here is the same id. Scores are put on one 1-10 scale.
SELECT
    a.title AS anime,
    a.year,
    round(a.score_arithmetic_geometric_mean, 2) AS anime_score,
    v.id AS vn,
    round(v.c_rating / 100, 2) AS vn_rating,
    v.c_votecount AS vn_votes
FROM vndb_vn_anime AS va
INNER JOIN vndb_vn AS v ON v.id = va.id
INNER JOIN anime_offline_database AS a ON has(a.anidb_ids, va.aid)
WHERE v.c_votecount >= 500 AND a.type = 'TV'
ORDER BY v.c_votecount DESC
LIMIT 1000;
