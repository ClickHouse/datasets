-- Multiple-origin prefixes on one day: more than one AS claiming to originate the same space.
-- Anycast looks like this and so does a hijack; the tell is whether the origins are related.
SELECT IPv6NumToString(prefix_ip) AS prefix, prefix_length,
       groupUniqArray(origin_asn) AS origins, uniqExact(peer_asn) AS peers
FROM bgp_ribs
WHERE collector = 'route-views2'
  AND snapshot_time = (SELECT max(snapshot_time) FROM bgp_ribs WHERE collector = 'route-views2')
GROUP BY prefix, prefix_length
HAVING length(origins) > 1
ORDER BY length(origins) DESC LIMIT 1000;
