-- The lookup this table exists for: one address, one range comparison, no join.
SELECT '8.8.8.8' AS address, asn, country, description
FROM ip2asn_ranges
WHERE snapshot_date = (SELECT max(snapshot_date) FROM ip2asn_ranges)
  AND range_start <= toIPv6('::ffff:8.8.8.8') AND range_end >= toIPv6('::ffff:8.8.8.8');
