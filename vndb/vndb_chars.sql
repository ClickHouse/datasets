-- Characters: sex and gender (with the spoiler-protected true values), blood type, measurements,
-- birthday, age, and their description.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_chars UUID '2c7fd12d-9121-543d-9e20-40c529174eb4'
(
    `id` String,
    `image` Nullable(String),
    `bloodt` LowCardinality(String),
    `cup_size` LowCardinality(String),
    `sex` LowCardinality(String),
    `spoil_sex` LowCardinality(Nullable(String)),
    `gender` LowCardinality(Nullable(String)),
    `spoil_gender` LowCardinality(Nullable(String)),
    `main` Nullable(String),
    `main_spoil` Int16,
    `s_bust` Int16,
    `s_waist` Int16,
    `s_hip` Int16,
    `birthday` Int16,
    `height` Int16,
    `weight` Nullable(Int16),
    `age` Nullable(Int16),
    `description` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
