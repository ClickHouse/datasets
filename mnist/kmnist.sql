-- Kuzushiji-MNIST: ten cursive hiragana in MNIST's format.
--
-- Kuzushiji is the flowing script Japanese was written in for a thousand years, and which few
-- people today can read. The ROIS-DS Center for Open Data in the Humanities cut 70,000 of its
-- characters out of 18th- and 19th-century books, one class for each of ten hiragana, and
-- published them as a drop-in replacement for MNIST (Clanuwat et al., 2018): 28 x 28 greyscale,
-- 60,000 / 10,000, the same four IDX files.
--
--     SELECT label, codepoint, char, count() FROM datasets.kmnist GROUP BY ALL ORDER BY label
--
-- `char` is the modern hiragana the class stands for - お, き, す, つ, な, は, ま, や, れ, を -
-- and what a row actually shows is one of the many cursive forms of it, some of which descend
-- from different kanji and look nothing alike. That is the difficulty the dataset was made for.
-- Same pixel layout as `mnist`. kuzushiji49 is the full 49-character set.
ATTACH TABLE datasets.kmnist UUID '0c418530-30a9-54f3-996c-d08217d490d8'
(
    split LowCardinality(String) COMMENT '''train'' (60,000) or ''test'' (10,000)',
    id UInt32 COMMENT 'Position in the source file, from 0',
    label UInt8 COMMENT '0 to 9',
    codepoint LowCardinality(String) COMMENT 'The class''s Unicode code point, e.g. U+304A',
    char LowCardinality(String) COMMENT 'The modern hiragana the class stands for',
    pixels String COMMENT '28 x 28 bytes, row-major, 0 background to 255 ink'
)
ENGINE = MergeTree
ORDER BY (split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
