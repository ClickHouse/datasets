-- What is here: visual novels by original language. For each language, how many releases,
-- characters and votes its titles have collected.
--
-- c_rating is VNDB's own Bayesian rating times 100 (so 785 means 7.85), and it is NULL for
-- titles with too few votes to rate. c_votecount is the raw count.
SELECT
    v.olang AS language,
    count() AS visual_novels,
    sum(r.releases) AS releases,
    sum(c.characters) AS characters,
    sum(v.c_votecount) AS votes,
    round(avgIf(v.c_rating, v.c_rating IS NOT NULL) / 100, 2) AS avg_rating
FROM vndb_vn AS v
LEFT JOIN (SELECT vid, count() AS releases FROM vndb_releases_vn GROUP BY vid) AS r ON r.vid = v.id
LEFT JOIN (SELECT vid, uniqExact(id) AS characters FROM vndb_chars_vns GROUP BY vid) AS c ON c.vid = v.id
GROUP BY language
ORDER BY visual_novels DESC
LIMIT 1000;
