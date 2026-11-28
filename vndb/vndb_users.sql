-- Users of VNDB, by name, who have not opted out of the export.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_users UUID '20c8634d-7696-5716-9a19-f133cb9740fd'
(
    `id` String,
    `ign_votes` Bool,
    `perm_imgvote` Bool,
    `perm_tag` Bool,
    `perm_lengthvote` Bool,
    `username` Nullable(String)
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
