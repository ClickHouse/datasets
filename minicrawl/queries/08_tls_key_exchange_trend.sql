-- TLS key exchange by month, as a percentage of the sites that completed a TLS handshake. RSA key transport and finite-field DHE have no forward secrecy; the gaps in the crawl (2025-10-14 to 2025-11-30, 2026-05-13 to 2026-11-19) show as missing months.
SELECT
    toStartOfMonth(date) AS month,
    count() AS handshakes,
    round(countIf(tls_version = '1.3') / handshakes * 100, 2) AS tls13_ecdhe,
    round(countIf(tls_version != '1.3' AND tls_cipher = 'ECDHE') / handshakes * 100, 2) AS tls12_ecdhe,
    round(countIf(tls_version != '1.3' AND tls_cipher = 'DHE') / handshakes * 100, 2) AS dhe,
    round(countIf(tls_version != '1.3' AND tls_cipher NOT IN ('ECDHE', 'DHE', 'ECDH')) / handshakes * 100, 2) AS rsa
FROM minicrawl
WHERE tls_version != ''
GROUP BY month
ORDER BY month;
