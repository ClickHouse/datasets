-- What the scan found. 0 is NOERROR - the address has a PTR name - and 3 is NXDOMAIN, no reverse
-- name at all. No other RCODE occurs.
--
-- The denominator worth remembering is that IPv4 has 4,294,967,296 addresses and roughly 3.7
-- billion of them are routable, so the rows here are the addresses that answered rather than the
-- address space. An address absent from this table was either unroutable or did not answer.
SELECT status,
       multiIf(status = 0, 'NOERROR', status = 3, 'NXDOMAIN', 'other') AS rcode,
       count() AS addresses,
       round(100 * count() / (SELECT count() FROM reversedns), 2) AS pct
FROM reversedns
GROUP BY status
ORDER BY addresses DESC;
