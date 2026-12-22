-- The biggest discussion threads of the last month: comments grouped by root_id (no recursion needed).
SELECT root_id, any(s.title) AS title, count() AS comments, uniq(by) AS commenters
FROM hackernews AS c FINAL
LEFT JOIN (SELECT id, title FROM hackernews FINAL WHERE type = 'story') AS s ON c.root_id = s.id
WHERE c.type = 'comment' AND c.time >= now() - INTERVAL 30 DAY
GROUP BY root_id ORDER BY comments DESC LIMIT 1000;
