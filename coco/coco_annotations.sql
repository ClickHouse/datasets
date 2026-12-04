-- COCO 2017 object instances: 896,782 objects in 80 categories over the train and val images,
-- each with its box, its segmentation and - for people - seventeen keypoints.
--
--     SELECT c.name, count() AS objects
--     FROM datasets.coco_annotations AS a JOIN datasets.coco_categories AS c
--          ON c.source = 'instances' AND c.id = a.category_id
--     GROUP BY c.name ORDER BY objects DESC LIMIT 10
--
-- The keypoints are folded in rather than given a table of their own. person_keypoints_*.json
-- holds the same annotations as the person rows of instances_*.json - same ids, same image,
-- same box, same polygons; the only difference is `area`, printed to fewer digits - and adds two
-- fields. So `keypoints` and `num_keypoints` are filled for category 1 and empty elsewhere.
--
-- The segmentation is one of two shapes, and which one depends on `iscrowd`:
--
--   - iscrowd = 0: `polygons`, one or more outlines, each a flat [x1, y1, x2, y2, ...] list in
--     pixels. An object hidden behind something is several polygons.
--   - iscrowd = 1: a run-length mask over the whole image, `rle_size` = [height, width] and
--     `rle_counts` alternating runs of background and foreground, column-major - the
--     uncompressed form, as the source has it. A crowd is one annotation for a mass of objects
--     too dense to outline one by one.
--
-- `bbox` is [x, y, width, height] from the top-left corner, in pixels - not two corners.
ATTACH TABLE datasets.coco_annotations UUID '846bd578-f971-5840-8a93-411ffd4265d1'
(
    id UInt64 COMMENT 'Annotation id',
    image_id UInt32 COMMENT 'Joins coco_images.id',
    split LowCardinality(String) COMMENT 'train or val',
    category_id UInt8 COMMENT 'Joins coco_categories.id where source = ''instances''',
    iscrowd Bool,
    area Float64 COMMENT 'Mask area in pixels',
    bbox Array(Float64) COMMENT '[x, y, width, height]',
    polygons Array(Array(Float32)) COMMENT 'Outlines, for iscrowd = 0',
    rle_counts Array(UInt32) COMMENT 'Uncompressed column-major RLE, for iscrowd = 1',
    rle_size Array(UInt16) COMMENT '[height, width] of the RLE mask',
    -- 17 x (x, y, visibility): visibility 0 = not labelled, 1 = labelled but hidden, 2 = visible.
    keypoints Array(UInt16) COMMENT 'Person keypoints, 51 values, empty for other categories',
    num_keypoints UInt8 COMMENT 'Keypoints with visibility > 0'
)
ENGINE = MergeTree
ORDER BY (image_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
