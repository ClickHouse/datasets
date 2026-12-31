-- The algorithms certificates are signed with, by issuer organization: ECDSA against RSA.
SELECT transform(cert_signature_alg,
           ['OID(1.2.840.10045.4.3.2)', 'OID(1.2.840.10045.4.3.3)', 'OID(1.2.840.10045.4.3.4)',
            'OID(1.2.840.113549.1.1.11)', 'OID(1.2.840.113549.1.1.12)', 'OID(1.2.840.113549.1.1.13)'],
           ['ECDSA, SHA-256', 'ECDSA, SHA-384', 'ECDSA, SHA-512', 'RSA, SHA-256', 'RSA, SHA-384', 'RSA, SHA-512'],
           cert_signature_alg) AS algorithm,
       extract(cert_issuer, 'O=([^,]+)') AS organization, uniq(cert_issuer, cert_serial) AS certificates
FROM certificate_transparency
WHERE timestamp >= '2026-12-30 12:00:00' AND timestamp < '2026-12-30 13:00:00'
GROUP BY ALL
ORDER BY certificates DESC
LIMIT 1000;
