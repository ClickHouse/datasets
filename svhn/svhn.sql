-- SVHN: 630,420 cropped house-number digits from Google Street View, pixels included.
--
-- The Street View House Numbers dataset of Netzer et al. (2011), in its "format 2": every digit
-- cut out of a house-number photograph and resized to 32 x 32, centred on the digit but with
-- its neighbours often visible at the edges. Three splits - 73,257 train, 26,032 test and
-- 531,131 "extra", the last described by the authors as "somewhat less difficult" and
-- conventionally added to the training set.
--
--     -- The classes are far from balanced: house numbers start with a 1 more often than not.
--     SELECT label, count() AS digits, round(100 * digits / sum(digits) OVER (), 1) AS pct
--     FROM datasets.svhn WHERE split = 'train' GROUP BY label ORDER BY label
--
-- `label` is the digit shown, 0-9. **The source writes zero as 10**, a MATLAB convention, and
-- this table stores it as 0; 1-9 are unchanged. Code that expects the original numbering wants
-- if(label = 0, 10, label).
--
-- `pixels` has the layout of cifar10.pixels, not the layout of the .mat file: 3,072 bytes,
-- planar - 1,024 red, 1,024 green, 1,024 blue - each plane row-major over 32 x 32, so channel c
-- of pixel (x, y) is byte c * 1024 + y * 32 + x, 0-based. The source stores X as a
-- 32 x 32 x 3 x N array (row, column, channel, image) and it was transposed to (image, channel,
-- row, column). reinterpret(pixels, 'Array(UInt8)') reads them all.
--
-- `id` is the 0-based index along the last axis of X in the split's file - the index torchvision
-- and TFDS use.
ATTACH TABLE datasets.svhn UUID 'aac8dac2-23ca-5980-897c-ab1f4a511b31'
(
    split LowCardinality(String) COMMENT 'train (73,257), test (26,032) or extra (531,131)',
    id UInt32 COMMENT '0-based index within the split''s .mat file',
    label UInt8 COMMENT 'The digit, 0-9; the source writes 0 as 10',
    pixels String COMMENT 'Always 3,072 bytes. Planar RGB: 1,024 red bytes, 1,024 green, 1,024 blue, each row-major 32 x 32'
)
ENGINE = MergeTree
ORDER BY (split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
