-- How much of GitHub's public activity GH Archive alone would have missed.
--
-- `source` records which archive an event was taken from, and the merge attributes an event to
-- gharchive whenever gharchive had it. So source = 'opendigger' is not a coincidence of which
-- download finished first - it means GH ARCHIVE DOES NOT HAVE THIS EVENT.
--
-- Only hours that were actually merged from both archives can answer this, which is why the join
-- to the ledger is there rather than a date filter: an hour loaded from GH Archive alone would
-- otherwise report a 0% shortfall, which is the opposite of the truth.
SELECT
    toDate(e.file_time) AS day,
    count() AS events,
    countIf(e.source = 'opendigger') AS only_opendigger,
    round(100 * countIf(e.source = 'opendigger') / count(), 1) AS pct_gh_archive_missed,
    uniqExact(e.file_time) AS hours_merged
FROM github_events AS e
INNER JOIN (
    SELECT file_time FROM github_events_hours FINAL
    WHERE has(sources, 'gharchive') AND has(sources, 'opendigger')
) AS l ON l.file_time = e.file_time
GROUP BY day
ORDER BY day;
