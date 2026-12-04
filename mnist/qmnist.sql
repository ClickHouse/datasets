-- QMNIST: MNIST reconstructed from NIST, with 50,000 test digits MNIST lost.
--
-- MNIST was built from NIST Special Database 19 by a procedure the original paper only sketched,
-- and its test set was cut from 60,000 digits to 10,000 - the other 50,000 were never released.
-- Yadav and Bottou (2019) rebuilt the procedure until its output matched MNIST's training digits
-- one for one, then ran it over the full test set: 60,000 training digits (MNIST's, in MNIST's
-- order) and 60,000 test digits, of which the first 10,000 are MNIST's test set and the next
-- 50,000 are the ones it lost.
--
--     -- The lost 50,000 are harder - the paper's LeNet-5 makes 0.82% errors on MNIST's test set
--     -- and 1.08% on them - but not because of who wrote them: the share of high-school
--     -- writers is the same, 0.500 against 0.492.
--     SELECT id < 10000 AS in_mnist, round(avg(hsf_series = 4), 3) AS students
--     FROM datasets.qmnist WHERE split = 'test' GROUP BY in_mnist
--
-- The pixels are the reconstruction, not MNIST's bytes: close but not identical, which is the
-- point of the paper - the reconstructed training set gives the same error rates as the
-- original. `mnist` holds the original pixels; both tables carry the same provenance columns,
-- which QMNIST ships as eight int32 columns per digit:
--
--     class, NIST HSF series, writer, digit index for that writer, NIST class code, global
--     NIST index, duplicate (always 0 here), unused
--
-- The class code is NIST's hexadecimal name for the class - 0x30, the ASCII code of '0' -
-- written out as the decimal number 30. So `nist_class` runs 30 to 39 and is always 30 + label;
-- it is not the ASCII code, which would be 48 to 57.
--
-- `nist_index` is the digit's index in the xnist table, which holds all 402,953 NIST digits.
ATTACH TABLE datasets.qmnist UUID '27549f51-d776-5262-ac3c-7b57b1ee0ec9'
(
    split LowCardinality(String) COMMENT '''train'' or ''test'', 60,000 each',
    id UInt32 COMMENT 'Position in the source file, from 0. Test ids below 10,000 are MNIST''s test set',
    label UInt8 COMMENT 'The digit, 0 to 9',
    hsf_series UInt8 COMMENT 'NIST form series: 0 or 1 for Census Bureau staff, 4 for high-school students',
    writer_id UInt16 COMMENT 'NIST writer',
    writer_digit UInt8 COMMENT 'Which of that writer''s digits this is, from 0',
    nist_class UInt8 COMMENT 'NIST''s class code, 30 to 39: the hex ASCII code written as a decimal, always 30 + label',
    nist_index UInt32 COMMENT 'Index into NIST SD19''s digits; joins xnist.id',
    pixels String COMMENT '28 x 28 bytes, row-major, 0 background to 255 ink'
)
ENGINE = MergeTree
ORDER BY (split, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
