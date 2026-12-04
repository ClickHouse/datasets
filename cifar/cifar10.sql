-- CIFAR-10: 60,000 labelled 32x32 colour images in ten classes, pixels included.
--
-- The tiny-images benchmark of Krizhevsky (2009): 50,000 training and 10,000 test images, 6,000
-- per class, the classes balanced exactly - 5,000 training and 1,000 test images of each.
--
--     -- How bright is each class, on average, without decoding a picture into a file?
--     SELECT label_name, round(avg(arrayAvg(reinterpret(pixels, 'Array(UInt8)'))), 1) AS brightness
--     FROM datasets.cifar10 GROUP BY label_name ORDER BY brightness DESC
--
-- `pixels` is the 3,072 bytes of the source record, untouched: planar, the 1,024 red values first,
-- then the 1,024 green, then the 1,024 blue, each plane row-major - so channel c (0 red, 1 green,
-- 2 blue) of the pixel at column x, row y is byte
--
--     c * 1024 + y * 32 + x          (0-based; add 1 for substring())
--
-- and reinterpret(pixels, 'Array(UInt8)') gives all 3,072 as an array in one step, which is how
-- the example queries read them. Avoid substring() per pixel inside a lambda: the string is
-- copied once per element.
--
-- `id` is the position of the image in its split in the order the source ships it - the five
-- training batches one after another - which is the index torchvision, TFDS and Keras use, so
-- `train[id]` in any of them is this row. `batch` and `batch_index` name the file and the record
-- inside it, for the original layout.
ATTACH TABLE datasets.cifar10 UUID 'd6735f48-e805-5d42-8b27-345a19ffc8dc'
(
    split LowCardinality(String) COMMENT 'train (50,000) or test (10,000)',
    -- data_batch_1 .. data_batch_5, test_batch: the file the record came from.
    batch LowCardinality(String),
    batch_index UInt16 COMMENT '0-based record number within the batch file',
    id UInt32 COMMENT '0-based index within the split, in source order',
    label UInt8 COMMENT '0-9, the class number the source assigns',
    label_name LowCardinality(String) COMMENT 'airplane, automobile, bird, cat, deer, dog, frog, horse, ship, truck',
    pixels String COMMENT 'Always 3,072 bytes. Planar RGB: 1,024 red bytes, 1,024 green, 1,024 blue, each row-major 32 x 32'
)
ENGINE = MergeTree
ORDER BY (split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
