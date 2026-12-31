-- Every entry of the public Certificate Transparency logs that ClickHouse's crawler follows: one row
-- per (log, index), with the entry's bytes exactly as the log serves them and the certificate in
-- them taken apart.
--
-- provider is the base URL of the log and log_id the index of the entry in it, from 0 with no gaps.
-- timestamp is when the log promised to include the certificate (the timestamp of the SCT);
-- timestamp_fetched is when the crawler read the entry.
--
-- leaf_input is the MerkleTreeLeaf of RFC 6962 and extra_data the chain: hashing leaf_input
-- (SHA-256 over a zero byte and the value) gives the leaf hash of the log's Merkle tree, so the
-- table can be verified against the root hashes in certificate_transparency_logs.
--
-- A certificate is logged twice, first as a precertificate (is_precert) and then, usually, as the
-- final certificate, and each of the two in several logs. So a certificate is about ten rows here:
-- count distinct (cert_issuer, cert_serial), not rows, to count certificates.
--
-- THE ORDER IS THE COMPRESSION. The copies of one certificate are logged within seconds to minutes
-- of each other, so the hour, then the issuer and the serial number, puts them side by side: on ten
-- minutes of all the logs of November 2026 that takes 185 bytes a row, against 779 ordered by
-- (provider, log_id) with the same codec. It also makes time the way into the table: always give a
-- range of timestamp. To find the certificates of a domain, start from certificate_transparency_domains.
--
-- ReplacingMergeTree, because the crawler sometimes reads a range twice. Every load is deduplicated
-- in itself, so without FINAL a count can be over only by entries re-read hours apart.
ATTACH TABLE datasets.certificate_transparency UUID '7d57c205-17da-528d-90ff-1fc56987188a'
(
    provider LowCardinality(String) COMMENT 'Base URL of the log' CODEC(ZSTD(1)),
    log_id UInt64 COMMENT 'Index of the entry in the log' CODEC(ZSTD(1)),
    timestamp DateTime64(3, 'UTC') COMMENT 'When the log accepted the certificate' CODEC(ZSTD(1)),
    timestamp_fetched DateTime64(3, 'UTC') COMMENT 'When the crawler read the entry' CODEC(ZSTD(1)),
    is_precert Bool COMMENT 'A precertificate rather than the final certificate' CODEC(ZSTD(1)),
    cert_issuer LowCardinality(String) CODEC(ZSTD(1)),
    cert_serial String COMMENT 'Serial number, hexadecimal with colons' CODEC(ZSTD(3)),
    cert_subject String CODEC(ZSTD(3)),
    cert_san Array(String) COMMENT 'Domain names the certificate is valid for; empty if it is for IP addresses' CODEC(ZSTD(3)),
    cert_not_before DateTime('UTC') CODEC(ZSTD(1)),
    cert_not_after DateTime('UTC') CODEC(ZSTD(1)),
    cert_signature_alg LowCardinality(String) CODEC(ZSTD(1)),
    chain_subject Array(String) COMMENT 'The certificates in extra_data, from the issuer up' CODEC(ZSTD(3)),
    chain_issuer Array(LowCardinality(String)) CODEC(ZSTD(3)),
    chain_serial Array(String) CODEC(ZSTD(3)),
    chain_not_before Array(DateTime('UTC')) CODEC(ZSTD(3)),
    chain_not_after Array(DateTime('UTC')) CODEC(ZSTD(3)),
    chain_signature_alg Array(LowCardinality(String)) CODEC(ZSTD(3)),
    leaf_input String COMMENT 'MerkleTreeLeaf, RFC 6962 section 3.4' CODEC(ZSTD(3)),
    extra_data String COMMENT 'The chain, RFC 6962 section 4.6' CODEC(ZSTD(3)),
    INDEX timestamp_fetched_minmax timestamp_fetched TYPE minmax GRANULARITY 1
)
ENGINE = ReplacingMergeTree(timestamp_fetched)
PARTITION BY toYYYYMM(timestamp)
ORDER BY (toStartOfHour(timestamp), cert_issuer, cert_serial, is_precert, provider, log_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
