-- Which networks and streaming services carry the best-rated scripted shows: the average TVmaze
-- user rating of their scripted shows, for those with at least 30 rated.
SELECT
    n.kind,
    n.name,
    n.country_code,
    count() AS rated_scripted_shows,
    round(avg(s.rating), 2) AS avg_rating,
    argMax(s.name, s.rating) AS best_rated
FROM tvmaze_shows AS s
INNER JOIN tvmaze_networks AS n
    ON n.kind = if(s.network_id IS NOT NULL, 'network', 'web_channel')
   AND n.id = coalesce(s.network_id, s.web_channel_id)
WHERE s.type = 'Scripted' AND s.rating IS NOT NULL
GROUP BY n.kind, n.name, n.country_code
HAVING rated_scripted_shows >= 30
ORDER BY avg_rating DESC
LIMIT 1000;
