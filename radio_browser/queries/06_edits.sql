-- What people edit: per month since the import of 2026-01-14/15, how many station versions were
-- written, how many of them created a station the log had not seen before, and which fields
-- changed from the version before.
SELECT
    toStartOfMonth(lastchangetime) AS month,
    count() AS versions,
    countIf(prev_name IS NULL) AS new_stations,
    countIf(prev_name IS NOT NULL AND name != prev_name) AS renamed,
    countIf(prev_name IS NOT NULL AND url != prev_url) AS stream_url_changed,
    countIf(prev_name IS NOT NULL AND tags != prev_tags) AS retagged,
    countIf(prev_name IS NOT NULL AND favicon != prev_favicon) AS new_logo
FROM
(
    SELECT
        lastchangetime, name, url, tags, favicon,
        lagInFrame(toNullable(name)) OVER w AS prev_name,
        lagInFrame(url) OVER w AS prev_url,
        lagInFrame(tags) OVER w AS prev_tags,
        lagInFrame(favicon) OVER w AS prev_favicon
    FROM datasets.radio_browser_changes FINAL
    WINDOW w AS (PARTITION BY stationuuid ORDER BY lastchangetime, changeuuid ROWS BETWEEN 1 PRECEDING AND CURRENT ROW)
)
WHERE lastchangetime >= '2026-01-16'
GROUP BY month
ORDER BY month
