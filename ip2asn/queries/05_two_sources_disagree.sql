-- Where the two independently built range mappings disagree about the same address. Both are
-- derived from BGP, so disagreement means one of them is stale or is resolving a MOAS differently.
SELECT a.asn AS iptoasn_asn, d.asn AS dbip_asn, count() AS ranges
FROM ip2asn_ranges AS a
INNER JOIN ip2asn_dbip AS d ON a.range_start = d.range_start
WHERE a.snapshot_date = (SELECT max(snapshot_date) FROM ip2asn_ranges)
  AND d.snapshot_month = (SELECT max(snapshot_month) FROM ip2asn_dbip)
  AND a.asn != d.asn AND a.asn != 0
GROUP BY iptoasn_asn, dbip_asn ORDER BY ranges DESC LIMIT 1000;
