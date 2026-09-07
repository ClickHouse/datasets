-- Discogs labels: labels, imprints and the pressing plants that made the records.
ATTACH TABLE datasets.discogs_labels UUID 'a31101e7-7f04-5cec-aaf5-12f7c095f6d5'
(
    id UInt32,
    name String,
    contact_info String,
    profile String,
    data_quality LowCardinality(String),
    urls Array(String),
    parent_label_id UInt32,                   -- 0 when the label is not an imprint of another
    parent_label_name String,
    sublabels Array(Tuple(id UInt32, name String))
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 86400;
