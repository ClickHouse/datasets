-- Created and last-modified dates, revision and number of edits and editors for every entry in the
-- database.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_entry_meta UUID 'c689654a-0ea7-5e8c-95c7-ced501a4602c'
(
    `id` String,
    `created` Date32,
    `lastmod` Date32,
    `revision` Int16,
    `num_edits` Int16,
    `num_users` Int16
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
