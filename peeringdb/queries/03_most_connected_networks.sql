-- The networks present at the most exchanges: the shape of a modern content or cloud network.
SELECT asn, any(name) AS name, uniqExact(ix_id) AS exchanges,
       formatReadableQuantity(sum(speed)) AS total_port_mbps
FROM peeringdb_net_ixlans
WHERE snapshot_date = (SELECT max(snapshot_date) FROM peeringdb_net_ixlans) AND status = 'ok'
GROUP BY asn ORDER BY exchanges DESC LIMIT 1000;
