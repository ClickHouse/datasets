-- Whether SMART sees it coming. These five attributes are the ones the literature points at:
-- reallocated sectors, reported uncorrectable errors, command timeouts, pending sectors and
-- uncorrectable sector counts. Compared between the drives that failed and the drives that did not.
-- It does see it coming, on average: failed drives carry around a hundred times the reallocated
-- sectors of survivors. On any individual drive it is far less decisive, which is the whole
-- difficulty with predicting failure from it.
--
-- Read smart_188 with suspicion. Its raw value packs three separate counters into one 48-bit field,
-- so the billions below are not a count of anything - they are three numbers wearing a trenchcoat.
-- Most raw SMART values are vendor-defined; 194, temperature, is the other notorious one.
SELECT
    fate,
    count() AS drives,
    round(avg(s5), 1)   AS smart_5_reallocated,
    round(avg(s187), 2) AS smart_187_uncorrectable,
    round(avg(s188), 2) AS smart_188_command_timeout,
    round(avg(s197), 2) AS smart_197_pending,
    round(avg(s198), 2) AS smart_198_offline_uncorrectable
FROM (
    SELECT
        serial_number,
        if(max(failure) > 0, 'failed', 'survived') AS fate,
        max(smart_5_raw)   AS s5,
        max(smart_187_raw) AS s187,
        max(smart_188_raw) AS s188,
        max(smart_197_raw) AS s197,
        max(smart_198_raw) AS s198
    FROM backblaze_drive_stats
    GROUP BY serial_number
)
GROUP BY fate
ORDER BY fate;
