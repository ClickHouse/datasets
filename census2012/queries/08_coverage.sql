-- What of the census is actually here. The loader writes a row per source file once its records are
-- in, so this is both the progress of the backfill and, when it is done, the proof that the whole
-- thing landed: 244,428 files, 9.7 TB of raw log, 265 billion records.
SELECT
    component,
    count() AS files,
    formatReadableQuantity(sum(rows)) AS records,
    formatReadableSize(sum(compressed_bytes)) AS downloaded,
    formatReadableSize(sum(raw_bytes)) AS unpacked,
    max(loaded_at) AS latest
FROM census2012_files FINAL
GROUP BY component
ORDER BY sum(raw_bytes) DESC;
