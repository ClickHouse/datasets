-- Releases that replace an earlier one.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_supersedes UUID '40dfc15b-a16d-57eb-a6a2-31c675584f0c'
(
    `id` String,
    `rid` String
)
ENGINE = MergeTree
ORDER BY (id, rid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
