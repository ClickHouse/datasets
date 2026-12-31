-- What has been loaded, one row per unit, written after its rows are in. Use FINAL.
--
-- A 'history' unit is the hours [from, to) of timestamp, of the entries fetched before the cutoff the
-- first run pinned; an 'update' unit is the entries fetched in [from, to). The update units follow
-- each other from the cutoff on without a gap, so the newest `to` is how current the dataset is.
ATTACH TABLE datasets.certificate_transparency_loads UUID '61efbf5d-2026-5d16-8cf6-c681eaee29c5'
(
    kind LowCardinality(String),
    from DateTime('UTC'),
    to DateTime('UTC'),
    source_rows UInt64 COMMENT 'Rows at the source, entries read twice included',
    entries UInt64 COMMENT 'Distinct entries loaded',
    loaded_at DateTime('UTC')
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (kind, from)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
