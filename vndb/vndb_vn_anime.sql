-- Which anime (vndb_anime) each visual novel is linked to.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_anime UUID 'bf5009cb-a021-5666-9863-92aed807fd75'
(
    `id` String,
    `aid` Int32
)
ENGINE = MergeTree
ORDER BY (id, aid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
