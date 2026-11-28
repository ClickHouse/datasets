-- Labels users have defined for their lists.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_ulist_labels UUID '073e0b25-14dd-54a0-87d4-854c05ffd6e3'
(
    `uid` String,
    `id` Int16,
    `label` String
)
ENGINE = MergeTree
ORDER BY (uid, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
