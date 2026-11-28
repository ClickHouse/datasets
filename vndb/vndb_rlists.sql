-- Users' release lists: what they own, and in which state.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_rlists UUID '39056dd6-66c8-5c4e-806b-46f2a85b3458'
(
    `uid` String,
    `rid` String,
    `added` Date32,
    `status` Int16
)
ENGINE = MergeTree
ORDER BY (uid, rid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
