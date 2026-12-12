-- How willing networks say they are to peer, and how that changed. 'Open' means "ask and we will".
SELECT toStartOfYear(snapshot_date) AS year, policy_general, count() AS networks
FROM peeringdb_networks
WHERE toDayOfYear(snapshot_date) = 1 AND policy_general != ''
GROUP BY year, policy_general ORDER BY year, networks DESC
FORMAT Chart
SETTINGS chart_series = 'policy_general';
