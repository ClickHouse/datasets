-- Every individual user's vote on a tag for a visual novel: -3..3, with spoiler level.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_tags_vn UUID '12e386ae-bf27-5732-a954-cc8ede35809c'
(
    `date` Date32,
    `tag` String,
    `vid` String,
    `uid` Nullable(String),
    `vote` Int16,
    `spoiler` Nullable(Int16),
    `ignore` Bool,
    `lie` Nullable(Bool),
    `notes` String
)
ENGINE = MergeTree
ORDER BY (tag, vid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
