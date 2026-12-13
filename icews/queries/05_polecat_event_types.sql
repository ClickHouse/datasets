-- POLECAT's event types and modes: what the PLOVER ontology distinguishes, how often each occurs,
-- and how hostile each reads on average.
SELECT
    quad_code,
    event_type,
    event_mode,
    count() AS events,
    round(avg(event_intensity), 2) AS mean_intensity
FROM polecat_events
GROUP BY quad_code, event_type, event_mode
ORDER BY quad_code, events DESC
LIMIT 1000;
