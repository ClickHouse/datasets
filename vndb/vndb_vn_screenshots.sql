-- Screenshots of visual novels, per release.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_screenshots UUID 'dc98b876-251a-5bd7-a53d-e73695ded897'
(
    `id` String,
    `scr` String,
    `rid` Nullable(String)
)
ENGINE = MergeTree
ORDER BY (id, scr)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
