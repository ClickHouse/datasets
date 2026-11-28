-- External links - a site and the identifier on it - that the *_extlinks tables point at.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_extlinks UUID '1c02a03c-3c7a-5c64-8a0e-cfdc9dbec0a9'
(
    `id` Int32,
    `site` LowCardinality(String),
    `value` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
