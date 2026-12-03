-- JA3 fingerprints of the TLS clients of malware, from abuse.ch's SSL Blacklist: the MD5 of a
-- client's TLS Client Hello parameters, which identifies the implementation rather than the
-- server, with when SSLBL first and last saw it.
--
--     SELECT reason, count(), min(first_seen), max(last_seen)
--     FROM datasets.abuse_ch_ja3_fingerprints GROUP BY reason ORDER BY count() DESC
--
-- A closed list: it has not changed since 2021-08-03 (its own "Last updated" line).
--
-- abuse.ch SSL Blacklist, CC0 1.0.
ATTACH TABLE datasets.abuse_ch_ja3_fingerprints UUID 'feaf4696-17ef-50a9-8ee1-ff6cc70305f5'
(
    ja3_md5 FixedString(32) COMMENT 'JA3 fingerprint, lower-case hex',
    first_seen DateTime,
    last_seen DateTime,
    reason LowCardinality(String) COMMENT 'Malware family as SSLBL gives it'
)
ENGINE = MergeTree
ORDER BY (reason, ja3_md5)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
