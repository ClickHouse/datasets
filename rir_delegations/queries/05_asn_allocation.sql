-- AS numbers handed out per year and per registry, and when 32-bit ASNs started being used.
SELECT toYear(delegated) AS allocated_in, registry,
       countIf(start_asn < 65536) AS asn_16bit, countIf(start_asn >= 65536) AS asn_32bit
FROM rir_delegations
WHERE resource_type = 'asn' AND delegated IS NOT NULL
  AND snapshot_date = (SELECT max(snapshot_date) FROM rir_delegations)
GROUP BY allocated_in, registry HAVING allocated_in >= 1990
ORDER BY allocated_in, registry
FORMAT Chart
SETTINGS chart_series = 'registry';
