-- Every AS one organisation runs. The registries have no cross-registry notion of a company, so
-- this mapping is the only way to ask the question.
SELECT o.org_name AS organisation, o.country, count() AS asns, groupArray(10)(a.asn) AS sample
FROM caida_as_organizations AS a
INNER JOIN caida_organizations AS o
  ON a.org_id = o.org_id AND a.snapshot_date = o.snapshot_date
WHERE a.snapshot_date = (SELECT max(snapshot_date) FROM caida_as_organizations)
GROUP BY organisation, o.country ORDER BY asns DESC LIMIT 1000;
