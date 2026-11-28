-- Who developed and who published each release.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_producers UUID 'bb93ea04-c5d0-59da-ae05-db8eec239a2c'
(
    `id` String,
    `pid` String,
    `developer` Bool,
    `publisher` Bool
)
ENGINE = MergeTree
ORDER BY (id, pid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
