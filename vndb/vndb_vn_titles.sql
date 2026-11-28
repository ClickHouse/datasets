-- Visual novel titles per language, original script and romanised.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_titles UUID '4c31d04b-489e-54b9-8173-21de564e3363'
(
    `id` String,
    `lang` LowCardinality(String),
    `official` Bool,
    `title` String,
    `latin` Nullable(String)
)
ENGINE = MergeTree
ORDER BY (id, lang)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
