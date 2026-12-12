-- How long editors stay: for everyone who made their first English Wikipedia edit in a given year,
-- the median number of days between that first edit and their last one.
SELECT
    cohort,
    count() AS editors,
    round(median(days_active)) AS median_days_active,
    round(median(edits)) AS median_edits
FROM (
    SELECT
        event_user_text,
        toYear(min(event_timestamp)) AS cohort,
        dateDiff('day', min(event_timestamp), max(event_timestamp)) AS days_active,
        count() AS edits
    FROM mediawiki_history
    WHERE wiki_db = 'enwiki' AND event_entity = 'revision' AND event_type = 'create'
      AND NOT event_user_is_anonymous AND event_user_text != ''
    GROUP BY event_user_text
)
GROUP BY cohort
ORDER BY cohort
FORMAT Chart
SETTINGS chart_y = 'median_days_active';
