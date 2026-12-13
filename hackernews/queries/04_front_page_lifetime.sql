-- How long stories stay in the top 30 of the front page (from the ranking snapshots).
SELECT id, any(title) AS title, min(update_time) AS first_seen, max(update_time) AS last_seen, dateDiff('minute', first_seen, last_seen) AS minutes_on_front_page
FROM hackernews_top ARRAY JOIN arraySlice(ids, 1, 30) AS id
LEFT JOIN (SELECT id, title FROM hackernews FINAL WHERE type = 'story') AS s USING id
WHERE type = 'top' AND update_time >= now() - INTERVAL 7 DAY
GROUP BY id ORDER BY minutes_on_front_page DESC LIMIT 1000;
