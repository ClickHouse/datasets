-- The three category vocabularies of COCO 2017, one row per (source, id).
--
--     SELECT id, name, supercategory FROM datasets.coco_categories WHERE source = 'instances'
--
-- `source` says which annotation table a category belongs to, and the three are not the same:
--
--   - instances: 80 thing categories, ids 1-90 with gaps (ten ids were dropped from the
--     original list and never reused). Person carries the keypoint names and skeleton.
--   - stuff: 91 stuff categories, ids 92-182, plus 183 'other' for every thing pixel.
--   - panoptic: 133, the 80 things with their instance ids and 53 stuff classes, some of them
--     merged from several stuff categories and numbered 184-200.
ATTACH TABLE datasets.coco_categories UUID 'c8d1c644-7405-500d-b331-da14afb809d1'
(
    source LowCardinality(String) COMMENT 'instances, stuff or panoptic',
    id UInt8,
    name String,
    supercategory String,
    isthing Int8 COMMENT 'Panoptic only: 1 for things, 0 for stuff; -1 elsewhere',
    keypoints Array(String) COMMENT 'Keypoint names, person only',
    skeleton Array(Array(UInt8)) COMMENT 'Pairs of 1-based keypoint indexes to join, person only'
)
ENGINE = MergeTree
ORDER BY (source, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
