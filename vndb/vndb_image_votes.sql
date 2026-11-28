-- Individual users' sexual and violence ratings of images.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_image_votes UUID 'de836177-0142-5c09-9cef-734ab64be50a'
(
    `id` String,
    `uid` Nullable(String),
    `date` Date32,
    `sexual` Int16,
    `violence` Int16,
    `ignore` Bool
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
