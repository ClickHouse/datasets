-- The networks with the best measured median download speed, among those with real sample sizes.
-- Join to ip2asn_ranges for the names.
SELECT s.scope_id AS asn, any(n.description) AS name,
       round(avg(s.med), 1) AS median_download_mbps,
       round(avg(s.rtt), 1) AS median_rtt_ms,
       formatReadableQuantity(sum(s.tests)) AS tests
FROM (SELECT scope_id, date, any(download_MED) AS med, any(download_minRTT_MED) AS rtt,
             any(dl_samples_day) AS tests
      FROM mlab_daily_stats WHERE scope = 'asn' AND date >= '2023-01-01'
      GROUP BY scope_id, date) AS s
LEFT JOIN (SELECT toString(asn) AS asn, any(description) AS description
           FROM ip2asn_ranges
           WHERE snapshot_date = (SELECT max(snapshot_date) FROM ip2asn_ranges) AND asn != 0
           GROUP BY asn) AS n ON s.scope_id = n.asn
GROUP BY asn HAVING sum(s.tests) > 500000
ORDER BY median_download_mbps DESC LIMIT 25;
