-- COCO-Stuff 2017: the amorphous regions of each train and val image - sky, grass, wall,
-- road - in 91 stuff categories, plus category 183 'other' covering everything that is a thing.
--
--     SELECT c.name, sum(s.area) AS pixels
--     FROM datasets.coco_stuff AS s JOIN datasets.coco_categories AS c
--          ON c.source = 'stuff' AND c.id = s.category_id
--     GROUP BY c.name ORDER BY pixels DESC LIMIT 10
--
-- Every region is a mask, so the segmentation here is always run-length, and always in the
-- compressed string form of the COCO API (`rle`, decoded by pycocotools' mask.decode with
-- `rle_size` as its size) - not the integer runs coco_annotations uses for crowds. Between them,
-- the regions of an image tile it: every pixel belongs to exactly one stuff category or to
-- 'other'.
--
-- The source also ships the same masks drawn as one PNG per image (stuff_*_pixelmaps.zip). They
-- are a rendering of these rows and are not loaded.
ATTACH TABLE datasets.coco_stuff UUID '59361250-7598-5a51-96ee-36e5e0caacda'
(
    id UInt64 COMMENT 'Annotation id',
    image_id UInt32 COMMENT 'Joins coco_images.id',
    split LowCardinality(String) COMMENT 'train or val',
    category_id UInt8 COMMENT 'Joins coco_categories.id where source = ''stuff''; 183 is other',
    iscrowd Bool,
    area Float64 COMMENT 'Mask area in pixels',
    bbox Array(Float64) COMMENT '[x, y, width, height]',
    rle String COMMENT 'Compressed COCO RLE of the mask',
    rle_size Array(UInt16) COMMENT '[height, width]'
)
ENGINE = MergeTree
ORDER BY (image_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
