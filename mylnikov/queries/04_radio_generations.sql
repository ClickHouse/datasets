-- The cell table caught the networks mid-transition: GSM being retired, UMTS and WCDMA in service,
-- LTE arriving. The dump stops in 2019, so 5G is not in it at all.
SELECT
    radio_type,
    count() AS cells,
    round(median(`range`)) AS median_range_m,
    min(created) AS first_seen,
    max(updated) AS last_updated
FROM mylnikov_cells
GROUP BY radio_type
ORDER BY cells DESC;
