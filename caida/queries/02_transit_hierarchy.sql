-- Who the internet pays. relationship = -1 means as1 is the provider, so the customer count is a
-- count of as2 grouped by as1 - the other way round counts providers.
SELECT r.as1 AS provider, any(o.as_name) AS name, count() AS customers
FROM caida_as_relationships AS r
LEFT JOIN (SELECT asn, argMax(as_name, snapshot_date) AS as_name
           FROM caida_as_organizations GROUP BY asn) AS o ON r.as1 = o.asn
WHERE r.serial = 2 AND r.relationship = -1
  AND r.snapshot_date = (SELECT max(snapshot_date) FROM caida_as_relationships WHERE serial = 2)
GROUP BY provider ORDER BY customers DESC LIMIT 1000;
