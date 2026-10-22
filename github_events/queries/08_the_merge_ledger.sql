-- What each archive offered for each hour, and what the merge kept.
--
-- merged_events = gharchive_events + opendigger_events - overlap_events, by construction, so a
-- row where that does not hold means an insert was partly undone.
--
-- `opendigger_pending` marks the hours loaded from GH Archive alone because OpenDigger could not
-- be fetched inside its time budget - it serves at roughly 3 KB/s from a single capped instance,
-- so this is the normal case rather than an error. backfill-opendigger/run.sh works through them.
SELECT
    file_time,
    sources,
    gharchive_events,
    opendigger_events,
    overlap_events,
    merged_events,
    merged_events = gharchive_events + opendigger_events - overlap_events AS arithmetic_holds,
    opendigger_pending,
    formatReadableSize(gharchive_bytes) AS gharchive_size,
    formatReadableSize(opendigger_bytes) AS opendigger_size
FROM github_events_hours FINAL
ORDER BY file_time DESC
LIMIT 48;
