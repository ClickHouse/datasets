-- One probe's view of its own line over the years: when its ASN or prefix changed, it changed
-- provider or its provider renumbered it.
SELECT min(snapshot_date) AS from_day, max(snapshot_date) AS to_day,
       asn_v4, prefix_v4, country_code, status_name
FROM atlas_probes
WHERE id = 1
GROUP BY asn_v4, prefix_v4, country_code, status_name
ORDER BY from_day;
