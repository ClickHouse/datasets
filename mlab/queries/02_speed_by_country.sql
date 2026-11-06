-- Median download speed by country, over time. One row per day per country: the day's figures are
-- repeated on all eight bucket rows, so any() rather than avg().
SELECT toStartOfQuarter(date) AS quarter, scope_id AS country,
       round(avg(med), 1) AS median_download_mbps,
       formatReadableQuantity(sum(tests)) AS total_tests
FROM (SELECT date, scope_id, any(download_MED) AS med, any(dl_samples_day) AS tests
      FROM mlab_daily_stats WHERE scope = 'country' GROUP BY date, scope_id)
GROUP BY quarter, country HAVING sum(tests) > 100000
ORDER BY quarter, median_download_mbps DESC;
