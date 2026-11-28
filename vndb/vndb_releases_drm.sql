-- DRM of each release.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_drm UUID 'dbfba3aa-c721-5f5d-8302-179439857b27'
(
    `id` String,
    `drm` Int32,
    `notes` String
)
ENGINE = MergeTree
ORDER BY (id, drm)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
