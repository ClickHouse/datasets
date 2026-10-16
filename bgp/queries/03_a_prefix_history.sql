-- Everything the collectors recorded about one prefix: who originated it, seen by how many peers,
-- on each snapshot. The sort key leads with the prefix, so this is a range scan however large the
-- table gets.
SELECT toDate(snapshot_time) AS day, origin_asn, uniqExact((collector, peer_asn)) AS vantage_points
FROM bgp_ribs
WHERE prefix_ip = toIPv6('::ffff:1.1.1.0') AND prefix_length = 24
GROUP BY day, origin_asn ORDER BY day, vantage_points DESC;
