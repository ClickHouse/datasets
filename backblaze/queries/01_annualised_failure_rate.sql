-- The number this dataset exists to produce: the annualised failure rate per model. One drive-day
-- is a day of exposure, so failures divided by drive-days, times 365, is the fraction of a fleet of
-- these you would expect to lose in a year. Models with little exposure are excluded - two failures
-- out of a hundred drive-days is not a rate, it is noise.
SELECT
    model,
    count() AS drive_days,
    uniqExact(serial_number) AS drives,
    sum(failure) AS failures,
    round(365 * sum(failure) / count() * 100, 3) AS annualised_failure_pct,
    round(max(capacity_bytes) / 1e12, 1) AS capacity_tb
FROM backblaze_drive_stats
GROUP BY model
HAVING drive_days > 100000 AND failures > 0
ORDER BY annualised_failure_pct DESC
LIMIT 1000;
