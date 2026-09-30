-- The bathtub curve, if it is there. SMART 9 is power-on hours, so bucketing failures by the age
-- the drive had reached shows whether drives die young, die old, or die at a steady rate. Exposure
-- has to be counted per bucket too, otherwise this just shows where the drive-days are.
SELECT
    intDiv(smart_9_raw, 8760) AS years_powered_on,
    count() AS drive_days,
    sum(failure) AS failures,
    round(365 * sum(failure) / count() * 100, 3) AS annualised_failure_pct,
    bar(365 * sum(failure) / count() * 100, 0, 10, 40) AS chart
FROM backblaze_drive_stats
WHERE smart_9_raw IS NOT NULL AND smart_9_raw BETWEEN 0 AND 175200
GROUP BY years_powered_on
HAVING drive_days > 100000
ORDER BY years_powered_on;
