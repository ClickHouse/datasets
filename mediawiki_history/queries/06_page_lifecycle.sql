-- Page events other than revisions: creations, moves, deletions and restorations per year.
SELECT
    toYear(event_timestamp) AS year,
    event_type,
    count() AS events
FROM mediawiki_history
WHERE event_entity = 'page' AND year BETWEEN 2001 AND toYear(now())
GROUP BY year, event_type
ORDER BY year, events DESC
FORMAT Chart
SETTINGS chart_series = 'event_type';
