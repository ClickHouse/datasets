-- How much of GitHub's public activity the hourly archive is missing.
--
-- Two sources land in this table and they are deduplicated in one direction only: an archive
-- file loaded after the fact never overwrites what the collector already captured. So for any
-- hour the collector was running,
--
--     source = 'firehose'   the collector saw it (whether or not the archive also did)
--     source = 'gharchive'  ONLY the archive had it - the collector missed it
--
-- and the archive's own shortfall is the other direction: events the collector has that the
-- archive's file did not contain. github_events_hours records the size of each file, so
-- gharchive_events is what the archive thought the hour was, and the row count here is what it
-- actually was.
--
-- The hours before the collector existed are all 'gharchive' and say nothing about loss; the
-- join to the ledger keeps them out.
SELECT
    e.file_time AS hour,
    count() AS events_in_table,
    l.gharchive_events AS archive_had,
    countIf(e.source = 'firehose') AS collector_had,
    countIf(e.source = 'gharchive') AS collector_missed,
    round(100 * (count() - l.gharchive_events) / nullIf(count(), 0), 1) AS pct_archive_missed
FROM github_events AS e
INNER JOIN (
    SELECT file_time, gharchive_events FROM github_events_hours FINAL
    WHERE insert_query_id NOT IN ('reconstructed', '')
) AS l ON l.file_time = e.file_time
WHERE e.file_time >= now() - INTERVAL 7 DAY
GROUP BY e.file_time, l.gharchive_events
ORDER BY hour DESC
LIMIT 1000;
