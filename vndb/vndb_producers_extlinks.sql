-- External links of producers (into vndb_extlinks).
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_producers_extlinks UUID 'add2fb56-b041-56c2-a4eb-fb8f38a32862'
(
    `id` String,
    `link` Int32
)
ENGINE = MergeTree
ORDER BY (id, link)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
