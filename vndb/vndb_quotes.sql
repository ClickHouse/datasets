-- Quotes from visual novels, with their score.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_quotes UUID '1b0bf1d7-8f80-5e4b-8287-daacbdb7a699'
(
    `id` String,
    `vid` String,
    `cid` Nullable(String),
    `score` Int16,
    `quote` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
