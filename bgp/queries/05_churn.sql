-- Routing churn: how many announcements and withdrawals per hour, and which prefixes flap most.
-- A prefix at the top of this list is costing every router on the internet work.
SELECT IPv6NumToString(prefix_ip) AS prefix, prefix_length,
       countIf(kind = 'A') AS announcements, countIf(kind = 'W') AS withdrawals
FROM bgp_updates
WHERE ts >= (SELECT max(ts) - INTERVAL 1 DAY FROM bgp_updates)
GROUP BY prefix, prefix_length
ORDER BY announcements + withdrawals DESC LIMIT 1000;
