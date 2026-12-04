-- Kuzushiji-Kanji: 140,424 cursive kanji in 3,832 classes, 64 x 64.
--
-- The third and largest of the Kuzushiji sets, and not an MNIST lookalike: kanji rather than
-- kana, bigger images, no train/test split, and a long tail, because that is how often the books
-- used them: 13 classes have more than a thousand images (the largest 1,768) while 1,866 - almost
-- half - have five or fewer. The source is a tar of PNGs in one directory per Unicode code point;
-- the loader decodes each and stores the pixels, so they are as reachable as every other table's.
--
-- 28 of the images are blank - every pixel 0 - across 27 classes, two of them 様. They are in the
-- source that way, and the monitor counts them so that a decoding fault cannot hide among them.
--
--     -- The long tail.
--     SELECT images, count() AS classes
--     FROM (SELECT codepoint, count() AS images FROM datasets.kuzushiji_kanji GROUP BY codepoint)
--     GROUP BY images ORDER BY images
--
-- `pixels` is 4,096 bytes, 64 x 64, row-major: pixel (x, y) is byte y * 64 + x. `file` is the PNG's
-- name without the extension, the only identifier the source gives a character image.
ATTACH TABLE datasets.kuzushiji_kanji UUID 'dfb1c580-9b18-5af1-b748-6fa2b733fb61'
(
    codepoint LowCardinality(String) COMMENT 'The kanji''s Unicode code point, e.g. U+5B87',
    char LowCardinality(String) COMMENT 'The kanji itself',
    file String COMMENT 'The source PNG''s name: sixteen hex digits',
    pixels String COMMENT '64 x 64 bytes, row-major'
)
ENGINE = MergeTree
ORDER BY (codepoint, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
