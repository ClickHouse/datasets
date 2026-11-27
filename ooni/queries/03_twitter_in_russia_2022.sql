-- The day Russia cut off Twitter. On 26 February 2022, two days into the invasion of Ukraine,
-- Russian ISPs started throttling and then blocking twitter.com; Roskomnadzor made it official on
-- 4 March. OONI Probe users in Russia were testing it throughout, and the anomaly rate jumps from
-- background noise to almost every measurement within days.
SELECT
    toDate(measurement_start_time) AS day,
    count() AS measurements,
    round(100 * countIf(anomaly) / count(), 1) AS anomaly_pct,
    bar(countIf(anomaly) / count(), 0, 1, 40) AS chart
FROM ooni_fastpath
WHERE measurement_start_time >= '2022-02-10' AND measurement_start_time < '2022-03-21'
  AND probe_cc = 'RU' AND test_name = 'web_connectivity'
  AND domain IN ('twitter.com', 'www.twitter.com', 'mobile.twitter.com')
  AND NOT msm_failure
GROUP BY day
ORDER BY day;
