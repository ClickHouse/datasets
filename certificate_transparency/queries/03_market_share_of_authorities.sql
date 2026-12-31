-- Who issues the certificates of the web: distinct certificates logged in one hour, by the
-- organization in the issuer's name. A certificate is in about ten rows - precertificate and final, in
-- several logs each - so it is the serial numbers that are counted.
SELECT extract(cert_issuer, 'O=([^,]+)') AS organization,
       uniq(cert_issuer, cert_serial) AS certificates,
       round(100 * certificates / sum(certificates) OVER (), 2) AS pct,
       bar(pct, 0, 100, 40) AS chart
FROM certificate_transparency
WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 13:00:00'
GROUP BY organization
ORDER BY certificates DESC
LIMIT 1000;
