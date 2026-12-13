-- The best-rated visual novels with at least a thousand votes. Ranked by VNDB's own rating,
-- with the median play time users reported.
--
-- The title shown is the official English one where there is one, and the romanised original
-- otherwise; vndb_vn_titles has every language.
SELECT
    v.id,
    coalesce(nullIf(en.title, ''), nullIf(orig.latin, ''), orig.title) AS title,
    v.olang AS language,
    v.c_rating / 100 AS rating,
    v.c_votecount AS votes,
    round(l.median_minutes / 60, 1) AS median_hours
FROM vndb_vn AS v
LEFT JOIN (SELECT id, any(title) AS title FROM vndb_vn_titles WHERE lang = 'en' AND official GROUP BY id) AS en
    ON en.id = v.id
LEFT JOIN vndb_vn_titles AS orig ON orig.id = v.id AND orig.lang = v.olang
LEFT JOIN (SELECT vid, median(length) AS median_minutes FROM vndb_vn_length_votes GROUP BY vid) AS l
    ON l.vid = v.id
WHERE v.c_votecount >= 1000
ORDER BY v.c_rating DESC
LIMIT 1000;
