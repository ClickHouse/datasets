-- Individual releases of visual novels: date (a YYYYMMDD integer), resolution, age rating,
-- voicing, animation, engine, barcode.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases UUID 'f80142d5-f455-5418-8db2-bbdd4878bdbc'
(
    `id` String,
    `gtin` Int64,
    `olang` LowCardinality(String),
    `released` Int32,
    `voiced` Int16,
    `reso_x` Int16,
    `reso_y` Int16,
    `minage` Nullable(Int16),
    `ani_story` Int16,
    `ani_ero` Int16,
    `ani_story_sp` LowCardinality(Nullable(String)),
    `ani_story_cg` LowCardinality(Nullable(String)),
    `ani_cutscene` LowCardinality(Nullable(String)),
    `ani_ero_sp` LowCardinality(Nullable(String)),
    `ani_ero_cg` LowCardinality(Nullable(String)),
    `ani_bg` Nullable(Bool),
    `ani_face` Nullable(Bool),
    `has_ero` Bool,
    `patch` Bool,
    `freeware` Bool,
    `uncensored` Nullable(Bool),
    `official` Bool,
    `catalog` String,
    `notes` String,
    `engine` Nullable(Int32)
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
