-- An Nmap fingerprint records the platform Nmap itself was running on in the SCAN(P=...) field, not
-- the platform of the target. In this dataset that field is a census of the botnet rather than of
-- the Internet: 420,000 devices with no password, and this is what they were.
SELECT
    extract(fingerprint, 'P=([^%)]+)') AS scanner_platform,
    count() AS fingerprints
FROM census2012_tcpip_fingerprints
GROUP BY scanner_platform
ORDER BY fingerprints DESC
LIMIT 1000;
