-- For how many days certificates are issued. The limit was 398 days until March 2026 and is 200 since;
-- 90 days is what Let's Encrypt made usual, and those of 6 days are its short-lived ones.
SELECT dateDiff('day', cert_not_before, cert_not_after + 1) AS days,
       uniq(cert_issuer, cert_serial) AS certificates,
       bar(certificates, 0, 1000000, 50) AS chart
FROM certificate_transparency
WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 13:00:00'
GROUP BY days
HAVING certificates > 10
ORDER BY days
LIMIT 1000;
