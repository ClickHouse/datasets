-- Within-country variation: US states ranked by median download speed.
SELECT scope_id AS region, round(avg(med), 1) AS median_download_mbps,
       formatReadableQuantity(sum(tests)) AS total_tests
FROM (SELECT scope_id, date, any(download_MED) AS med, any(dl_samples_day) AS tests
      FROM mlab_daily_stats
      WHERE scope = 'region' AND scope_id LIKE 'US-%' AND date >= '2023-01-01'
      GROUP BY scope_id, date)
GROUP BY region ORDER BY median_download_mbps DESC LIMIT 1000;
