-- CIFAR-100: 60,000 labelled 32x32 colour images in a hundred classes, pixels included.
--
-- The companion of CIFAR-10, from the same 80 Million Tiny Images collection and the same report
-- (Krizhevsky, 2009). A hundred fine classes, 600 images each - 500 training and 100 test - and
-- each fine class belongs to one of twenty coarse "superclasses" of five.
--
--     -- The five fine classes inside each superclass.
--     SELECT coarse_label_name, arraySort(groupUniqArray(label_name)) AS classes
--     FROM datasets.cifar100 GROUP BY coarse_label_name ORDER BY coarse_label_name
--
-- `pixels` has the same layout as cifar10's: the 3,072 bytes of the source record, planar - 1,024
-- red, 1,024 green, 1,024 blue, each plane row-major over 32 x 32 - so channel c of pixel (x, y)
-- is byte c * 1024 + y * 32 + x, 0-based. reinterpret(pixels, 'Array(UInt8)') reads them all.
--
-- `id` is the record number within train.bin or test.bin, which is also the index torchvision,
-- TFDS and Keras use. The two label columns carry the source's numbers: `label` is the fine label
-- (0-99) and `coarse_label` the superclass (0-19), both indexing the name files in alphabetical
-- order, as shipped.
ATTACH TABLE datasets.cifar100 UUID '3ca52439-e525-5500-af9f-0db570548509'
(
    split LowCardinality(String) COMMENT 'train (50,000) or test (10,000)',
    id UInt32 COMMENT '0-based record number within train.bin or test.bin',
    coarse_label UInt8 COMMENT '0-19, the superclass',
    coarse_label_name LowCardinality(String) COMMENT 'e.g. aquatic_mammals, vehicles_1',
    label UInt8 COMMENT '0-99, the fine class',
    label_name LowCardinality(String) COMMENT 'e.g. apple, aquarium_fish, beaver',
    pixels String COMMENT 'Always 3,072 bytes. Planar RGB: 1,024 red bytes, 1,024 green, 1,024 blue, each row-major 32 x 32'
)
ENGINE = MergeTree
ORDER BY (split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
