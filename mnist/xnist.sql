-- xnist: every digit in NIST Special Database 19, prepared the way MNIST's were.
--
-- 402,953 handwritten digits, in NIST's own partition and writer order, centred and scaled to
-- 28 x 28 by QMNIST's reconstruction of the MNIST procedure. MNIST and QMNIST are subsets of
-- this table: their `nist_index` is its `id`.
--
--     -- The digits MNIST and QMNIST left out, per writer group.
--     SELECT hsf_series, count() AS digits,
--            countIf(id NOT IN (SELECT nist_index FROM datasets.qmnist)) AS never_used
--     FROM datasets.xnist GROUP BY hsf_series ORDER BY hsf_series
--
-- NIST contains three digits twice. `duplicate_of` is the id of the digit a row duplicates and
-- NULL otherwise; the source writes 0 for "none", which is also a valid id, so it is NULL here.
-- Same pixel layout as `mnist`: 784 bytes, row-major, 0 background to 255 ink.
ATTACH TABLE datasets.xnist UUID 'ecb5f651-2950-561c-bbf3-019468a74a79'
(
    id UInt32 COMMENT 'Position in the file, from 0; also NIST''s global digit index',
    label UInt8 COMMENT 'The digit, 0 to 9',
    hsf_series UInt8 COMMENT 'NIST form series: 0-3 Census Bureau staff, 4 high-school students, 6 and 7 further NIST forms; there is no 5',
    writer_id UInt16 COMMENT 'NIST writer',
    writer_digit UInt8 COMMENT 'Which of that writer''s digits this is, from 0',
    nist_class UInt8 COMMENT 'NIST''s class code, 30 to 39: the hex ASCII code written as a decimal, always 30 + label',
    duplicate_of Nullable(UInt32) COMMENT 'The id this digit duplicates, or NULL',
    pixels String COMMENT '28 x 28 bytes, row-major, 0 background to 255 ink'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
