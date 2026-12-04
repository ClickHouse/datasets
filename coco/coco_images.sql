-- COCO 2017: every image of the four splits, with the JPEG itself in the row.
--
-- 287,360 photographs from Flickr - 118,287 train, 5,000 val, 40,670 test and 123,403 unlabeled -
-- each stored exactly as the zip on images.cocodataset.org ships it, so `image` is a JPEG of
-- 163 KB on average that writes back out byte for byte:
--
--     SELECT image FROM datasets.coco_images WHERE id = 139
--     INTO OUTFILE '000000000139.jpg' FORMAT RawBLOB
--
-- The image id is unique across all four splits, and it is what every annotation table joins on.
--
-- `width` and `height` are the source's metadata; the loader also read every image's own header
-- and refuses a split where the two disagree, so they are the size of the picture actually in
-- the row. Not every image is colour: `components` is 1 for the greyscale ones, and a pipeline
-- that assumes three channels falls over on them.
--
-- Each image carries its own licence: `license` joins coco_licenses, and the three non-commercial
-- ones cover 68.9% of the images. See the README.
ATTACH TABLE datasets.coco_images UUID '42432c7d-598e-5b53-9b33-c18d97f37586'
(
    id UInt32 COMMENT 'COCO image id, unique across the splits',
    split LowCardinality(String) COMMENT 'train, val, test or unlabeled',
    -- test-dev is the half of test2017 whose results the evaluation server reports publicly.
    test_dev Bool COMMENT 'In the test-dev subset of test2017',
    file_name String COMMENT 'e.g. 000000000139.jpg',
    width UInt16,
    height UInt16,
    license UInt8 COMMENT 'Joins coco_licenses.id',
    flickr_url String COMMENT 'Empty for test2017, whose image info omits it',
    coco_url String,
    date_captured DateTime COMMENT 'As the source states it, no time zone',
    -- Read from the file itself. Every image is a JPEG but three, which are PNGs under .jpg names
    -- as published: train2017/000000320612.jpg and unlabeled2017/000000286535.jpg and 000000347614.jpg.
    format LowCardinality(String) COMMENT 'jpeg, or png for the three images that are',
    components UInt8 COMMENT 'Colour components: 3, or 1 for greyscale',
    progressive Bool COMMENT 'Progressive JPEG (or interlaced PNG) rather than baseline',
    image String COMMENT 'The image file, exactly as published'
)
ENGINE = MergeTree
-- One partition per split, because a split is the unit the loader replaces: it stages one zip,
-- checks it, and swaps that partition alone.
PARTITION BY split
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
