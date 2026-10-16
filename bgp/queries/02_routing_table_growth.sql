-- The size of the global routing table, year by year, as one long-running collector saw it.
-- This is the curve every "are we running out of routing slots" argument is about.
SELECT toStartOfYear(snapshot_time) AS year,
       uniqExact((prefix_ip, prefix_length)) AS distinct_prefixes,
       uniqExact(origin_asn) AS origin_ases,
       uniqExact(peer_asn) AS peers
FROM bgp_ribs
WHERE collector = 'route-views2' AND toDayOfYear(snapshot_time) = 1
GROUP BY year ORDER BY year;
