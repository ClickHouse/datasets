-- The registration history of one block, as a range scan on the sort key: every day it was
-- listed, collapsed into the intervals over which nothing changed.
SELECT registry, country, status, opaque_id,
       min(snapshot_date) AS valid_from, max(snapshot_date) AS valid_to, count() AS days
FROM rir_delegations
WHERE resource_type = 'ipv4' AND start_ip = toIPv6('::ffff:8.8.8.0')
GROUP BY registry, country, status, opaque_id ORDER BY valid_from;
