-- Address blocks that changed country: the market in IPv4 space, visible as a change between two
-- consecutive snapshots of the same resource.
SELECT IPv6NumToString(start_ip) AS block, value AS addresses,
       groupArray(country) AS countries, min(snapshot_date) AS first_seen, max(snapshot_date) AS last_seen
FROM (SELECT start_ip, value, country, min(snapshot_date) AS snapshot_date
      FROM rir_delegations
      WHERE resource_type = 'ipv4' AND status = 'allocated' AND country != ''
      GROUP BY start_ip, value, country)
GROUP BY block, addresses HAVING length(countries) > 1
ORDER BY addresses DESC LIMIT 1000;
