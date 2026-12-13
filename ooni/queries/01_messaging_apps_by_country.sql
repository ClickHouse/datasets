-- Where WhatsApp, Telegram, Signal and Facebook Messenger are blocked. Each app has its own OONI test,
-- and the share of anomalous measurements per country over the last year is how OONI Explorer's
-- own dashboards show it: a country near 100% for an app is one where it does not work. Countries
-- with fewer than 500 measurements are left out, because a handful of probes on one bad network
-- looks the same as a block.
SELECT
    probe_cc,
    test_name,
    count() AS measurements,
    round(100 * countIf(anomaly AND NOT msm_failure) / countIf(NOT msm_failure), 1) AS anomaly_pct,
    bar(countIf(anomaly AND NOT msm_failure) / countIf(NOT msm_failure), 0, 1, 30) AS chart
FROM ooni_fastpath
WHERE test_name IN ('whatsapp', 'telegram', 'signal', 'facebook_messenger')
  AND measurement_start_time >= now() - INTERVAL 1 YEAR
GROUP BY probe_cc, test_name
HAVING measurements >= 500 AND anomaly_pct >= 30
ORDER BY anomaly_pct DESC
LIMIT 1000;
