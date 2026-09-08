-- The JSONBench dataset: one billion Bluesky events, as published by ClickHouse for the JSON
-- analytics benchmark at https://github.com/ClickHouse/JSONBench.
--
-- The JSON type declaration and the sort order are JSONBench's, so that numbers measured against this
-- table are comparable with the published results. Two deliberate departures, both explained in the
-- README: the explicit CODEC(ZSTD(1)) is dropped so the collection's ZSTD(6) default applies, and the
-- experimental object serialization settings are omitted so that older readers can attach the table.
ATTACH TABLE datasets.jsonbench UUID '488892dd-ccbb-56dc-bfaf-5fd2bcd36ed6'
(
    `data` JSON(
        max_dynamic_paths = 0,
        kind LowCardinality(String),
        commit.operation LowCardinality(String),
        commit.collection LowCardinality(String),
        did String,
        time_us UInt64)
)
ENGINE = MergeTree
ORDER BY (
    data.kind,
    data.commit.operation,
    data.commit.collection,
    data.did,
    fromUnixTimestamp64Micro(data.time_us))
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
