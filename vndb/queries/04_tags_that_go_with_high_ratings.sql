-- Which tags go with high ratings? The average rating of the visual novels a tag is applied to,
-- for tags on at least 300 rated titles, against the overall average.
--
-- vndb_tags_vn is every individual vote; a tag "applies" to a title when its votes average
-- above zero, which is the rule VNDB's own pages use. Spoiler and sexual-content tags are kept.
WITH applied AS
(
    SELECT tag, vid FROM vndb_tags_vn WHERE NOT ignore GROUP BY tag, vid HAVING avg(vote) > 0
)
SELECT
    t.name AS tag,
    t.cat AS category,
    count() AS titles,
    round(avg(v.c_rating) / 100, 2) AS avg_rating,
    round(avg(v.c_rating) / 100 - (SELECT avg(c_rating) / 100 FROM vndb_vn WHERE c_rating IS NOT NULL), 2) AS vs_overall
FROM applied AS a
INNER JOIN vndb_vn AS v ON v.id = a.vid
INNER JOIN vndb_tags AS t ON t.id = a.tag
WHERE v.c_rating IS NOT NULL
GROUP BY tag, category
HAVING titles >= 300
ORDER BY avg_rating DESC
LIMIT 1000;
