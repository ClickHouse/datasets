-- What each hourly file held, and how much of it was new.
--
-- `gharchive_new_events` is a measurement rather than bookkeeping: the archive is loaded after
-- the fact, so for any hour the collector was running, whatever the file contains that the
-- collector did not already have is exactly what the firehose missed. For hours before the
-- collector existed it is simply the whole file.
--
-- A row whose insert_query_id is 'reconstructed' was rebuilt from the table rather than recorded
-- at load time, and its byte count is 0.
SELECT
    file_time,
    gharchive_events,
    gharchive_new_events,
    round(100 * gharchive_new_events / nullIf(gharchive_events, 0), 1) AS pct_new,
    formatReadableSize(gharchive_bytes) AS file_size,
    loaded_at
FROM github_events_hours FINAL
WHERE insert_query_id NOT IN ('reconstructed', '')
ORDER BY file_time DESC
LIMIT 1000;
