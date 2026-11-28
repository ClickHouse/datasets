-- External links (stores, official pages) of releases.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_extlinks UUID '7a6c488c-5a5e-519b-9bdb-cb7279b426d7'
(
    `id` String,
    `link` Int32
)
ENGINE = MergeTree
ORDER BY (id, link)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
