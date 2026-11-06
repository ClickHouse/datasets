-- Who passed most accurately, for anyone with a thousand passes. 1801 is the accurate tag.
SELECT p.short_name AS player,
       any(p.role_name) AS role,
       count() AS passes,
       countIf(has(e.tags, 1801)) AS accurate,
       round(100 * countIf(has(e.tags, 1801)) / count(), 1) AS pct
FROM soccer_events AS e
INNER JOIN soccer_players AS p ON p.player_id = e.player_id
WHERE e.event_name = 'Pass'
GROUP BY player
HAVING passes >= 1000
ORDER BY pct DESC
LIMIT 25;
