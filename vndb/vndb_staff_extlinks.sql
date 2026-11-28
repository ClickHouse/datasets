-- External links of staff.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_staff_extlinks UUID 'c5719a14-220e-599e-af70-7f33139aae8a'
(
    `id` String,
    `link` Int32
)
ENGINE = MergeTree
ORDER BY (id, link)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
