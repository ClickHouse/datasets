-- How much of the thirteen years is here, by the ledger, and what the table holds.
SELECT
    (SELECT count() FROM backblaze_files) AS archives_loaded,
    (SELECT sum(days) FROM backblaze_files) AS days,
    count() AS drive_days,
    uniqExact(serial_number) AS distinct_drives,
    uniqExact(model) AS models,
    min(date) AS first_day,
    max(date) AS last_day,
    sum(failure) AS failures
FROM backblaze_drive_stats;
