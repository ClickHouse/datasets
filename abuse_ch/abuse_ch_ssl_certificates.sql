-- TLS certificates abuse.ch's SSL Blacklist (SSLBL) has seen on malware command-and-control
-- servers and botnets, since 2014: one row per certificate, by its SHA-1 fingerprint, with when
-- it was listed and why.
--
--     SELECT reason, count() AS certificates, min(listed_at), max(listed_at)
--     FROM datasets.abuse_ch_ssl_certificates GROUP BY reason ORDER BY certificates DESC LIMIT 20
--
-- `reason` is the family and role as SSLBL writes it ("PureRAT C&C", "Dridex C&C", "Malware C&C");
-- `malware` is the same with the " C&C" suffix removed.
--
-- abuse.ch SSL Blacklist, CC0 1.0.
ATTACH TABLE datasets.abuse_ch_ssl_certificates UUID '75a5ca22-580a-548c-b2eb-f9ac3bd0906c'
(
    listed_at DateTime COMMENT 'When SSLBL listed the certificate, UTC',
    sha1 FixedString(40) COMMENT 'SHA-1 fingerprint of the certificate, lower-case hex',
    reason LowCardinality(String) COMMENT 'Listing reason as SSLBL gives it, e.g. "Dridex C&C"',
    malware LowCardinality(String) COMMENT 'reason without its " C&C" suffix'
)
ENGINE = MergeTree
ORDER BY (malware, listed_at, sha1)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
