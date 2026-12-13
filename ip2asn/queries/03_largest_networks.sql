-- The ASes holding the most IPv4 address space. The ranges are inclusive and stored as IPv4-mapped
-- IPv6, so the address count is the difference of the two as 32-bit numbers, plus one.
SELECT asn, any(description) AS name, any(country) AS country, count() AS ranges,
       formatReadableQuantity(sum(toUInt64(toUInt32(toIPv4(range_end)))
                                - toUInt64(toUInt32(toIPv4(range_start))) + 1)) AS ipv4_addresses
FROM ip2asn_ranges
WHERE snapshot_date = (SELECT max(snapshot_date) FROM ip2asn_ranges) AND asn != 0
  AND range_start >= toIPv6('::ffff:0.0.0.0') AND range_end <= toIPv6('::ffff:255.255.255.255')
GROUP BY asn
ORDER BY sum(toUInt64(toUInt32(toIPv4(range_end))) - toUInt64(toUInt32(toIPv4(range_start))) + 1) DESC
LIMIT 1000;
