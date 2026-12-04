-- TLS key exchange negotiated with the top million sites (latest crawl). The key exchange is the first word of a TLS 1.2 cipher suite (ECDHE, DHE; none for RSA key transport), while TLS 1.3 always uses ephemeral (EC)DHE and the curl transcript does not record the group.
SELECT
    multiIf(tls_version = '1.3', '(EC)DHE, TLS 1.3', tls_cipher IN ('ECDHE', 'DHE', 'ECDH'), concat(tls_cipher, ', TLS ', tls_version), concat('RSA, TLS ', tls_version)) AS key_exchange,
    count() AS sites,
    round(sites / sum(sites) OVER () * 100, 2) AS percent
FROM minicrawl
WHERE date = (SELECT max(date) FROM minicrawl) AND tls_version != ''
GROUP BY key_exchange
ORDER BY sites DESC;
