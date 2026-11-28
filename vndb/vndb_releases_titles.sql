-- Release titles per language, with a machine-translation flag.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_titles UUID 'b6d38d98-536e-5af0-9c4f-26313dcf7730'
(
    `id` String,
    `lang` LowCardinality(String),
    `mtl` Bool,
    `title` Nullable(String),
    `latin` Nullable(String)
)
ENGINE = MergeTree
ORDER BY (id, lang)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
