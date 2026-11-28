-- Character names per language, in the original script and romanised.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_chars_names UUID '070e3532-010e-536a-b4aa-5db1d2c70acc'
(
    `id` String,
    `lang` LowCardinality(String),
    `name` String,
    `latin` Nullable(String)
)
ENGINE = MergeTree
ORDER BY (id, lang)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
