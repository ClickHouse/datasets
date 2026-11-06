-- What a football match is made of, by event type. Passing is most of it.
SELECT event_name,
       sub_event_name,
       count() AS events,
       round(100 * count() / sum(count()) OVER (), 2) AS pct
FROM soccer_events
GROUP BY event_name, sub_event_name
ORDER BY events DESC
LIMIT 40;
