-- One network's footprint over ten years, collapsed to the days something changed.
SELECT min(snapshot_date) AS from_day, max(snapshot_date) AS to_day,
       ix_count, fac_count, policy_general, info_traffic
FROM peeringdb_networks
WHERE asn = 13335
GROUP BY ix_count, fac_count, policy_general, info_traffic
ORDER BY from_day;
