-- The certificates of every domain name: one row per (name, certificate), built from
-- certificate_transparency as it is loaded. The precertificate, the final certificate and all their
-- copies in different logs are one row.
--
-- Ordered by the name with its labels reversed, so a domain and everything under it is one range:
--
--     WHERE domain_reversed = 'com.example' OR startsWith(domain_reversed, 'com.example.')
--
-- A wildcard is a name like any other, 'com.example.*'. Names are in lower case.
--
-- first_logged and last_logged are the smallest and largest timestamp of the certificate's log
-- entries: use first_logged to find the entries themselves in certificate_transparency, by time.
--
-- Rows of one certificate loaded at different times are combined by merges, so group by the key, or
-- use FINAL, where a row must be counted once.
ATTACH TABLE datasets.certificate_transparency_domains UUID '9cef9c11-e2a8-5c2b-b110-66c807ed1f1e'
(
    domain_reversed String COMMENT 'com.example.www for www.example.com' CODEC(ZSTD(3)),
    domain String ALIAS arrayStringConcat(arrayReverse(splitByChar('.', domain_reversed)), '.'),
    not_after DateTime('UTC') CODEC(ZSTD(1)),
    issuer LowCardinality(String) CODEC(ZSTD(1)),
    serial String COMMENT 'Serial number, hexadecimal with colons' CODEC(ZSTD(3)),
    not_before SimpleAggregateFunction(any, DateTime('UTC')) CODEC(ZSTD(1)),
    has_certificate SimpleAggregateFunction(max, Bool) COMMENT 'The final certificate was logged, not only the precertificate' CODEC(ZSTD(1)),
    first_logged SimpleAggregateFunction(min, DateTime64(3, 'UTC')) CODEC(ZSTD(1)),
    last_logged SimpleAggregateFunction(max, DateTime64(3, 'UTC')) CODEC(ZSTD(1))
)
ENGINE = AggregatingMergeTree
ORDER BY (domain_reversed, not_after, issuer, serial)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
