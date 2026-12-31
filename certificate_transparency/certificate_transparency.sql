-- Every entry of the public Certificate Transparency logs that ClickHouse's crawler follows: one row
-- per (log, index), with the entry's bytes exactly as the log serves them and the certificate in
-- them taken apart.
--
-- provider is the base URL of the log and log_id the index of the entry in it, from 0 with no gaps.
-- timestamp is when the log promised to include the certificate (the timestamp of the SCT);
-- timestamp_fetched is when the crawler read the entry.
--
-- leaf_input is the entry as the log serves it: for an RFC 6962 log the MerkleTreeLeaf, with the chain in
-- extra_data; for a static log the entry of its data tile, which ends with the hashes of the issuers
-- (certificate_transparency_issuers), and an empty extra_data. queries/10_leaf_hashes.sql has the hash
-- of the log's Merkle tree for both.
--
-- A certificate is logged twice, first as a precertificate (is_precert) and then, usually, as the
-- final certificate, and each of the two in several logs. So a certificate is about ten rows here:
-- count distinct (cert_issuer, cert_serial), not rows, to count certificates.
--
-- THE ORDER IS THE COMPRESSION. The copies of one certificate are logged within seconds to minutes
-- of each other, so the hour, then the issuer and the serial number, puts them side by side: in a sample
-- of November 2026 that took 185 bytes a row, against 779 ordered by (provider, log_id) with the
-- same codec, and a full hour takes 137. It also makes time the way into the table: always give a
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
    chain_subject Array(String) COMMENT 'The chain; for a precertificate it begins with the precertificate itself' CODEC(ZSTD(3)),
    chain_issuer Array(LowCardinality(String)) CODEC(ZSTD(3)),
    chain_serial Array(String) CODEC(ZSTD(3)),
    chain_not_before Array(DateTime('UTC')) CODEC(ZSTD(3)),
    chain_not_after Array(DateTime('UTC')) CODEC(ZSTD(3)),
    chain_signature_alg Array(LowCardinality(String)) CODEC(ZSTD(3)),
    leaf_input String COMMENT 'MerkleTreeLeaf of RFC 6962, or the tile entry of a static log' CODEC(ZSTD(3)),
    extra_data String COMMENT 'The chain, RFC 6962 section 4.6; empty for static logs' CODEC(ZSTD(3)),
    INDEX timestamp_fetched_minmax timestamp_fetched TYPE minmax GRANULARITY 1
)
ENGINE = ReplacingMergeTree(timestamp_fetched)
PARTITION BY toYYYYMM(timestamp)
ORDER BY (toStartOfHour(timestamp), cert_issuer, cert_serial, is_precert, provider, log_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
