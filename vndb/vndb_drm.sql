-- The DRM schemes releases are tagged with, and what each one restricts.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_drm UUID 'a361f3dc-3e89-584b-859f-52b2aba92391'
(
    `id` Int32,
    `disc` Bool,
    `cdkey` Bool,
    `activate` Bool,
    `alimit` Bool,
    `account` Bool,
    `online` Bool,
    `cloud` Bool,
    `physical` Bool,
    `name` String,
    `description` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
