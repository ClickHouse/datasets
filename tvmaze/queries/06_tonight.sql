-- What airs in the next 24 hours, worldwide: the episodes TVmaze has scheduled, by UTC air time,
-- with the network and the show's weight (TVmaze's popularity score).
SELECT
    e.airstamp,
    s.name AS show,
    e.season,
    e.number,
    e.name AS episode,
    n.name AS on,
    s.weight
FROM tvmaze_episodes AS e
INNER JOIN tvmaze_shows AS s ON s.id = e.show_id
LEFT JOIN tvmaze_networks AS n
    ON n.kind = if(s.network_id IS NOT NULL, 'network', 'web_channel')
   AND n.id = coalesce(s.network_id, s.web_channel_id)
WHERE e.airstamp BETWEEN now() AND now() + INTERVAL 1 DAY
ORDER BY s.weight DESC, e.airstamp
LIMIT 1000;
