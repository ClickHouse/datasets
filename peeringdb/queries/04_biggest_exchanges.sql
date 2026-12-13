-- The largest exchanges by registered members, and by the port capacity those members declare.
SELECT i.name AS exchange, i.country, count() AS members,
       formatReadableQuantity(sum(m.speed) * 1000000) AS declared_capacity_bps
FROM peeringdb_net_ixlans AS m
INNER JOIN (SELECT id, name, country FROM peeringdb_ixps
            WHERE snapshot_date = (SELECT max(snapshot_date) FROM peeringdb_ixps)) AS i
  ON m.ix_id = i.id
WHERE m.snapshot_date = (SELECT max(snapshot_date) FROM peeringdb_net_ixlans) AND m.status = 'ok'
GROUP BY exchange, i.country ORDER BY members DESC LIMIT 1000;
