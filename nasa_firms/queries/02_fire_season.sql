-- The fire season: detections by month in Australia vs. Canada.
SELECT toMonth(acq_date) AS month, countIf(country = 'Australia') AS australia, countIf(country = 'Canada') AS canada FROM firms GROUP BY month ORDER BY month;
