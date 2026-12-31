-- The algorithms certificates are signed with, by issuer organization: ECDSA against RSA.
SELECT cert_signature_alg, extract(cert_issuer, 'O=([^,]+)') AS organization, uniq(cert_issuer, cert_serial) AS certificates
FROM certificate_transparency
WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 13:00:00'
GROUP BY ALL
ORDER BY certificates DESC
LIMIT 1000;
