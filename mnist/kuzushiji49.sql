-- Kuzushiji-49: 270,912 cursive characters, all 48 hiragana and one iteration mark.
--
-- The bigger sibling of kmnist: 232,365 training and 38,547 test images, 28 x 28 greyscale, in
-- 49 classes - all 48 hiragana including the archaic ゐ and ゑ, plus ゝ, the mark that repeats the
-- previous kana. Unlike kmnist it is not balanced. Classes are capped at 7,000 images, 6,000 for
-- training and 1,000 for test, and 31 of the 49 reach the cap; below it they keep the proportion
-- the books used them in, down to 456 images of ゑ. That is why the paper reports accuracy
-- balanced per class rather than over all images.
--
-- Test image 14953, a こ, is blank: every pixel is 0. It is in the source that way.
--
--     -- The imbalance.
--     SELECT char, count() AS images FROM datasets.kuzushiji49 GROUP BY char ORDER BY images DESC
--
-- Distributed as NumPy .npz archives rather than IDX; the loader reads the uint8 arrays out of
-- them and checks each against the shape its header declares. Same pixel layout as `mnist`.
ATTACH TABLE datasets.kuzushiji49 UUID '53786d76-bb74-52c9-a759-c0e20c28c0c4'
(
    split LowCardinality(String) COMMENT '''train'' (232,365) or ''test'' (38,547)',
    id UInt32 COMMENT 'Position in the source array, from 0',
    label UInt8 COMMENT '0 to 48',
    codepoint LowCardinality(String) COMMENT 'The class''s Unicode code point, e.g. U+3042',
    char LowCardinality(String) COMMENT 'The hiragana the class stands for',
    pixels String COMMENT '28 x 28 bytes, row-major, 0 background to 255 ink'
)
ENGINE = MergeTree
ORDER BY (split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
