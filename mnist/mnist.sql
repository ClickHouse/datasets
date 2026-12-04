-- MNIST: the 70,000 handwritten digits, with the writer of each one.
--
-- LeCun, Cortes and Burges' benchmark - 60,000 training and 10,000 test digits, 28 x 28 pixels,
-- greyscale - exactly as the four IDX files the dataset has always been distributed in, read from
-- PyTorch's mirror (the original yann.lecun.com/exdb/mnist answers 404). The four files match the
-- MD5 sums torchvision has pinned for years.
--
--     -- How much ink each digit takes. A 1 is a stroke; an 8 is two loops.
--     SELECT label, round(avg(arrayCount(p -> p > 0, reinterpret(pixels, 'Array(UInt8)')))) AS ink
--     FROM datasets.mnist GROUP BY label ORDER BY label
--
-- `pixels` is the image itself: 784 bytes, row-major, one byte per pixel, 0 for the background
-- and 255 for full ink. Pixel (x, y) is byte y * 28 + x, so
--
--     reinterpret(pixels, 'Array(UInt8)')[y * 28 + x + 1]
--
-- reads it, and queries/04 draws digits straight from this column with FORMAT PNG. The layout is
-- the same in every table of this dataset; only kuzushiji_kanji is a different size, 64 x 64.
--
-- It is a String rather than FixedString(784) because ClickHouse refuses a FixedString longer than
-- 256 bytes without allow_suspicious_fixed_string_types - on the reader's side too, at ATTACH. The
-- loader checks every image's size against the file header instead, and the monitor checks it
-- again in the table.
--
-- The writer columns are what MNIST never shipped. Yadav and Bottou's QMNIST (2019)
-- reconstructed the dataset from NIST Special Database 19 and traced every MNIST digit to the
-- form it was written on: QMNIST's training set is MNIST's, one for one and in order, and its
-- test set starts with MNIST's 10,000. The loader checks that alignment rather than trusting it:
-- the label in both sources has to agree for all 70,000, and it does. The pixels here are
-- MNIST's own; QMNIST's reconstruction of them is in the `qmnist` table.
--
-- Which writers is the interesting part. NIST's official training data was written by Census
-- Bureau employees (HSF series 0 to 3, writers 0 to 2099) and its test data by high-school
-- students (series 4, writers 2100 to 2599), whose digits are harder. MNIST took its staff
-- digits from series 0 alone - writers 0 to 373 - and mixed the two groups into both halves:
--
--     train   60,000 digits   30,950 staff, 29,050 students   539 writers (289 staff, 250 students)
--     test    10,000 digits    4,999 staff,  5,001 students   297 writers  (48 staff, 249 students)
--
-- and kept each writer on one side: no writer has digits in both training and test. The cut is
-- by writer number - training has staff 0 to 288 and students 2100 to 2349, test has staff 326
-- to 373 and students 2351 to 2599 - so the test set is not a sample of the training writers
-- but of new ones, which is what makes it a test of generalisation to unseen handwriting.
-- queries/03 shows the split.
ATTACH TABLE datasets.mnist UUID 'a4f5d743-ccf9-5df5-9e26-9b2ba9f7f1f1'
(
    split LowCardinality(String) COMMENT '''train'' (60,000) or ''test'' (10,000)',
    id UInt32 COMMENT 'Position in the source file, from 0: the index every paper means by "test digit 247"',
    label UInt8 COMMENT 'The digit, 0 to 9',
    hsf_series UInt8 COMMENT 'NIST form series: 0 for Census Bureau staff, 4 for high-school students',
    writer_id UInt16 COMMENT 'NIST writer: 0-373 staff, 2100-2599 students',
    writer_digit UInt8 COMMENT 'Which of that writer''s digits this is, from 0',
    nist_index UInt32 COMMENT 'Index into NIST SD19''s digits; joins xnist.id',
    pixels String COMMENT '28 x 28 bytes, row-major, 0 background to 255 ink'
)
ENGINE = MergeTree
ORDER BY (split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
