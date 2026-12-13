-- Probes that have been online longest. Probe 1 has been connected since October 2010.
SELECT id, country_code, asn_v4, first_connected,
       round(total_uptime / 86400) AS days_online, status_name
FROM atlas_probes
WHERE snapshot_date = (SELECT max(snapshot_date) FROM atlas_probes)
ORDER BY total_uptime DESC LIMIT 1000;
