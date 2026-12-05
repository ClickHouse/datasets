-- What is here: each day's trace, how much of it survived, and what it holds.
--
-- The logger started a new file every day at 10:05 UTC (11:05 local time, as in the file names),
-- and the archive kept the first 100 MiB of each, so a day runs from 10:05 until the cut, five to
-- thirteen hours later. Only the last file is whole: the measurement ended at 16:05 on 23 April.
-- 20 April 2004 is missing altogether.
SELECT
    t.trace AS day,
    round(100 * t.archived_bytes / t.original_bytes) AS percent_kept,
    formatDateTime(t.first_event, '%H:%i') AS from_utc,
    formatDateTime(t.last_event, '%H:%i') AS to_utc,
    countIf(e.type = 'CONNECT') AS connects,
    countIf(e.type = 'PING') AS pings,
    countIf(e.type = 'PONG') AS pongs,
    countIf(e.type = 'QUERY') AS queries,
    countIf(e.type = 'HIT') AS hits
FROM gnutella_traces AS t
LEFT JOIN gnutella_events AS e ON e.trace = t.trace
GROUP BY t.trace, t.archived_bytes, t.original_bytes, t.first_event, t.last_event
ORDER BY day;
