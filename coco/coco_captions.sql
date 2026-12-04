-- COCO 2017 captions: five or so human-written sentences for every train and val image.
--
--     SELECT caption FROM datasets.coco_captions WHERE image_id = 139
--
-- Written by crowd workers asked to describe the image in a sentence, and published as typed:
-- the leading capital, the final full stop, a trailing space or a stray newline are each
-- sometimes there and sometimes not. Normalise before comparing.
ATTACH TABLE datasets.coco_captions UUID '44411a03-e47a-5354-8ed4-17351441c427'
(
    id UInt32 COMMENT 'Caption id',
    image_id UInt32 COMMENT 'Joins coco_images.id',
    split LowCardinality(String) COMMENT 'train or val',
    caption String
)
ENGINE = MergeTree
ORDER BY (image_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
