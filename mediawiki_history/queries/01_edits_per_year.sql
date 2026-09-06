-- How many revisions the whole of Wikimedia produced each year, and how many of them a bot made.
SELECT
    toYear(event_timestamp) AS year,
    count() AS revisions,
    countIf(notEmpty(event_user_is_bot_by)) AS by_bots,
    round(100 * by_bots / revisions, 1) AS bot_percent,
    bar(revisions, 0, max(revisions) OVER (), 60) AS chart
FROM mediawiki_history
WHERE event_entity = 'revision' AND event_type = 'create' AND year BETWEEN 2001 AND toYear(now())
GROUP BY year
ORDER BY year;
