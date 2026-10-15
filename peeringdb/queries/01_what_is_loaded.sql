-- Coverage, and how the registry grew.
SELECT toStartOfYear(snapshot_date) AS year, max(nets) AS networks, max(ixps) AS exchanges,
       max(facs) AS facilities, max(presences) AS exchange_presences
FROM (
    SELECT snapshot_date,
           (SELECT count() FROM peeringdb_networks AS x WHERE x.snapshot_date = d.snapshot_date) AS nets,
           0 AS ixps, 0 AS facs, 0 AS presences
    FROM (SELECT DISTINCT snapshot_date FROM peeringdb_networks WHERE toDayOfYear(snapshot_date) = 1) AS d
)
GROUP BY year ORDER BY year;
