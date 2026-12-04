-- COCO panoptic 2017: the segmentation mask of every train and val image, as the PNG the
-- source publishes.
--
--     SELECT mask FROM datasets.coco_panoptic_masks WHERE image_id = 139
--     INTO OUTFILE '000000000139.png' FORMAT RawBLOB
--
-- An RGB PNG the size of the image. A pixel of colour (r, g, b) belongs to the segment of
-- coco_panoptic_segments with id = r + 256 * g + 65536 * b in the same image; black (0, 0, 0)
-- is unlabelled. PNG is compressed, so unlike the segment rows these masks are not readable from
-- SQL - they are here so that the whole panoptic release is in one place.
ATTACH TABLE datasets.coco_panoptic_masks UUID '9ffaed03-0aaa-5996-8b6b-f64f1cc6497a'
(
    image_id UInt32 COMMENT 'Joins coco_images.id',
    split LowCardinality(String) COMMENT 'train or val',
    file_name String COMMENT 'e.g. 000000000139.png',
    mask String COMMENT 'RGB PNG, segment id = r + 256 g + 65536 b'
)
ENGINE = MergeTree
ORDER BY image_id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
