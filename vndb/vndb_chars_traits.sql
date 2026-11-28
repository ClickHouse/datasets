-- Traits (vndb_traits) assigned to characters, with spoiler level.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_chars_traits UUID '9a18a0fd-99e0-5acb-ae56-822e09cb7b7c'
(
    `id` String,
    `tid` String,
    `spoil` Int16,
    `lie` Bool
)
ENGINE = MergeTree
ORDER BY (id, tid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
