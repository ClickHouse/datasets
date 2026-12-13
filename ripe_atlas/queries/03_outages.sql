-- Probes in the same AS losing their connection within the same minute: what an outage looks like
-- from the inside.
SELECT toStartOfMinute(timestamp) AS minute, asn, count() AS probes_lost,
       groupUniqArray(5)(prefix) AS prefixes
FROM atlas_connections
WHERE event = 'disconnect' AND asn IS NOT NULL
GROUP BY minute, asn HAVING probes_lost >= 5
ORDER BY probes_lost DESC LIMIT 1000;
