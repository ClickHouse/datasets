-- Users' play-time votes, in minutes, with speed and the releases played.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_length_votes UUID 'f61c9f3e-d210-5d08-999a-73afa2b7f87b'
(
    `vid` String,
    `uid` Nullable(String),
    `date` Date32,
    `length` Int16,
    `speed` Nullable(Int16),
    `rid` Array(String),
    `notes` String,
    `lang` Array(LowCardinality(String))
)
ENGINE = MergeTree
ORDER BY (vid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
