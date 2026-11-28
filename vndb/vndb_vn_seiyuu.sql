-- Voice actors (a staff alias) of characters per visual novel.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_seiyuu UUID 'c4f7e048-72eb-5f34-928e-3a3b33c0fa8d'
(
    `id` String,
    `cid` String,
    `aid` Int32,
    `note` String
)
ENGINE = MergeTree
ORDER BY (id, aid, cid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
