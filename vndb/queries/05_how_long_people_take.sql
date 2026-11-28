-- How long do visual novels take? Users' play-time votes against VNDB's length categories.
--
-- `length` on vndb_vn is the category an editor picked (1 very short ... 5 very long, 0 or NULL
-- when nobody has set one); vndb_vn_length_votes is what players report, in minutes, with how fast they read
-- (speed: 0 slow, 1 normal, 2 fast).
SELECT
    v.length AS editor_category,
    count() AS votes,
    uniqExact(l.vid) AS titles,
    round(quantile(0.25)(l.length) / 60, 1) AS p25_hours,
    round(median(l.length) / 60, 1) AS median_hours,
    round(quantile(0.75)(l.length) / 60, 1) AS p75_hours,
    round(medianIf(l.length, l.speed = 0) / 60, 1) AS median_hours_slow_readers,
    round(medianIf(l.length, l.speed = 2) / 60, 1) AS median_hours_fast_readers
FROM vndb_vn_length_votes AS l
INNER JOIN vndb_vn AS v ON v.id = l.vid
GROUP BY editor_category
ORDER BY editor_category;
