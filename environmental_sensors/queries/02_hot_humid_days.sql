-- Days with the most overly hot and humid readings.
SELECT date, count() AS readings FROM sensors WHERE temperature >= 40 AND temperature <= 50 AND humidity >= 90 GROUP BY date ORDER BY readings DESC LIMIT 1000;
