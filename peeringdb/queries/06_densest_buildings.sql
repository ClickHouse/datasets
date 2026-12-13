-- The buildings the most networks are in. These are the physical chokepoints of the internet.
SELECT f.name AS facility, f.city, f.country, count() AS networks
FROM peeringdb_net_facilities AS nf
INNER JOIN (SELECT id, name, city, country FROM peeringdb_facilities
            WHERE snapshot_date = (SELECT max(snapshot_date) FROM peeringdb_facilities)) AS f
  ON nf.fac_id = f.id
WHERE nf.snapshot_date = (SELECT max(snapshot_date) FROM peeringdb_net_facilities) AND nf.status = 'ok'
GROUP BY facility, f.city, f.country ORDER BY networks DESC LIMIT 1000;
