-- The logs, and the newest signed tree head of each that the crawler has seen: how many entries the
-- log says it has, and the root hash it signed over them. One row per log with FINAL.
--
-- kind is the protocol: rfc6962 (get-sth and get-entries), static (the tiled static-ct-api, whose
-- signed head is the text in checkpoint_body), or static-sth (tiles, with an RFC 6962 head).
-- Logs that have been shut down keep their entries in certificate_transparency and may be absent here.
ATTACH TABLE datasets.certificate_transparency_logs UUID '5b2d0d81-e25c-5f95-b61b-8bb6f6c99cdc'
(
    provider LowCardinality(String) COMMENT 'Base URL of the log',
    kind LowCardinality(String),
    checked_at DateTime64(3, 'UTC'),
    tree_size UInt64 COMMENT 'Entries in the log, by its signed tree head',
    sth_timestamp DateTime64(3, 'UTC'),
    sth_root_hash String COMMENT 'Base64',
    sth_signature String COMMENT 'Base64',
    checkpoint_body String
)
ENGINE = ReplacingMergeTree(checked_at)
ORDER BY provider
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
