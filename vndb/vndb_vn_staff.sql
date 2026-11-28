-- Staff credits of visual novels: who did what.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_staff UUID '2e79f98a-a738-544f-bcc9-652d9db117e9'
(
    `id` String,
    `aid` Int32,
    `role` LowCardinality(String),
    `eid` Nullable(Int16),
    `note` String
)
ENGINE = MergeTree
ORDER BY (id, aid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
