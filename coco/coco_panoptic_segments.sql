-- COCO panoptic 2017: every train and val image divided into non-overlapping segments, each
-- either one countable thing (a person, a car) or a region of stuff (sky, road), 133 categories.
--
--     SELECT c.name, c.isthing, count() AS segments
--     FROM datasets.coco_panoptic_segments AS p JOIN datasets.coco_categories AS c
--          ON c.source = 'panoptic' AND c.id = p.category_id
--     GROUP BY c.name, c.isthing ORDER BY segments DESC LIMIT 10
--
-- The segment's pixels are in coco_panoptic_masks, a PNG per image, where a pixel of colour
-- (r, g, b) belongs to the segment with id = r + 256 * g + 256 * 256 * b. Black is unlabelled.
-- So `id` is unique within an image, not across the table.
--
-- The panoptic categories are their own set: things keep the instance ids 1-90, but stuff was
-- merged into 53 coarser classes, and the merged ones (184-200, 'tree-merged' and friends) exist
-- nowhere else. Join on source = 'panoptic'.
ATTACH TABLE datasets.coco_panoptic_segments UUID '5703c9aa-f8c4-5de3-9010-13563aba691c'
(
    image_id UInt32 COMMENT 'Joins coco_images.id and coco_panoptic_masks.image_id',
    split LowCardinality(String) COMMENT 'train or val',
    id UInt32 COMMENT 'Segment id = r + 256 g + 65536 b of its colour in the mask; unique per image',
    category_id UInt8 COMMENT 'Joins coco_categories.id where source = ''panoptic''',
    iscrowd Bool,
    area UInt32 COMMENT 'Pixels',
    bbox Array(UInt32) COMMENT '[x, y, width, height]'
)
ENGINE = MergeTree
ORDER BY (image_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
