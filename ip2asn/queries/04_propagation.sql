-- Prefixes that almost nobody sees. A low hit count means the route is not propagating - a
-- misconfiguration, a very local announcement, or something being tested.
SELECT IPv6NumToString(prefix_ip) AS prefix, prefix_length, asn, hits
FROM ip2asn_prefixes
WHERE snapshot_date = (SELECT max(snapshot_date) FROM ip2asn_prefixes)
ORDER BY hits ASC LIMIT 1000;
