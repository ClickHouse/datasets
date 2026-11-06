-- What of OpenINTEL is actually here. The loader writes a row per month of each measurement once its
-- records are in, so this is the progress of the backfill and, when it is done, the proof that all
-- 25 TB of it landed.
SELECT
    dataset,
    source,
    count() AS units,
    formatReadableSize(sum(bytes)) AS downloaded,
    formatReadableQuantity(sum(rows)) AS total_rows,
    min(loaded_at) AS first_loaded,
    max(loaded_at) AS last_loaded
FROM openintel_loads FINAL
GROUP BY dataset, source
ORDER BY sum(bytes) DESC
LIMIT 1000;
