-- The fleet growing, and getting bigger per drive. Backblaze went from a few thousand drives to
-- hundreds of thousands, and the average capacity climbed with every generation.
SELECT
    toStartOfMonth(date) AS month,
    uniqExact(serial_number) AS drives,
    round(avg(capacity_bytes) / 1e12, 2) AS mean_capacity_tb,
    round(sum(capacity_bytes) / 1e15, 2) AS fleet_petabytes,
    sum(failure) AS failures
FROM backblaze_drive_stats
GROUP BY month ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'drives';
