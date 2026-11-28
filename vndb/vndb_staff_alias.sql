-- Names of staff; aid is the alias id that vndb_vn_staff and vndb_vn_seiyuu point at.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_staff_alias UUID '80eafb65-f740-5722-8886-8fe769bae52a'
(
    `id` String,
    `aid` Int32,
    `name` String,
    `latin` Nullable(String)
)
ENGINE = MergeTree
ORDER BY (aid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
