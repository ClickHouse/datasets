-- The malware families whose command-and-control servers presented the most blacklisted TLS
-- certificates, with the span over which SSLBL listed them. AsyncRAT leads with 1,461 certificates
-- since 2019; Dridex's 736 all date from 2015-2020, and "Malware" is SSLBL's label for a C&C server
-- it could not attribute.
SELECT
    malware,
    count() AS certificates,
    min(listed_at) AS first_listed,
    max(listed_at) AS last_listed
FROM datasets.abuse_ch_ssl_certificates
GROUP BY malware
ORDER BY certificates DESC
LIMIT 1000
