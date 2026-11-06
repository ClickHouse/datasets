-- What is here, by competition.
SELECT m.competition AS competition,
       count(DISTINCT m.match_id) AS matches,
       min(m.date) AS first,
       max(m.date) AS last,
       count() AS events
FROM soccer_matches AS m
INNER JOIN soccer_events AS e ON e.match_id = m.match_id
GROUP BY competition
ORDER BY events DESC;
