-- Every image (cover, screenshot, character picture) with its size and the aggregate of
-- vndb_image_votes.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_images UUID '64c2f35d-28d4-5ee1-a2e9-2d973b22ec8e'
(
    `id` String,
    `width` Int16,
    `height` Int16,
    `c_votecount` Int16,
    `c_sexual_avg` Int16,
    `c_sexual_stddev` Int16,
    `c_violence_avg` Int16,
    `c_violence_stddev` Int16,
    `c_weight` Int16
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
