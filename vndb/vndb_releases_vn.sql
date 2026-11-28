-- Which visual novels a release contains, and whether completely, partially or as a trial.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_vn UUID '60b928fa-901f-5cad-8519-26d71123690f'
(
    `id` String,
    `vid` String,
    `rtype` LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (id, vid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
