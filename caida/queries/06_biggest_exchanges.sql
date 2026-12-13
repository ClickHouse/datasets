-- The largest internet exchanges by the number of networks present.
SELECT i.name AS exchange, i.country, i.region, count() AS member_asns
FROM caida_ixp_members AS m
INNER JOIN (SELECT ix_id, argMax(name, snapshot) AS name, argMax(country, snapshot) AS country,
                   argMax(region, snapshot) AS region
            FROM caida_ixps GROUP BY ix_id) AS i ON m.ix_id = i.ix_id
WHERE m.snapshot = (SELECT max(snapshot) FROM caida_ixp_members)
GROUP BY exchange, i.country, i.region
ORDER BY member_asns DESC LIMIT 1000;
