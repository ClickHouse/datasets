-- Churn in the directory, from Radio Browser's own daily backups: how many stations each file had,
-- and how many were new or gone since the file before. (arrayExcept takes numbers, not UUIDs,
-- hence the toUInt128.)
WITH days AS
(
    SELECT backup_time, groupArray(toUInt128(stationuuid)) AS s
    FROM datasets.radio_browser_backups
    GROUP BY backup_time
)
SELECT
    toDate(backup_time) AS day,
    length(s) AS stations,
    length(arrayExcept(s, prev)) AS added,
    length(arrayExcept(prev, s)) AS removed
FROM
(
    SELECT backup_time, s, lagInFrame(s) OVER (ORDER BY backup_time ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) AS prev
    FROM days
)
WHERE length(prev) > 0
ORDER BY day
FORMAT Chart
SETTINGS chart_y = 'stations';
