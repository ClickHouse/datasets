-- The b-files: every term OEIS publishes for a sequence, not just the sixty that fit on screen.
--
-- An OEIS entry stores its terms in three lines - %S, %T and %U - capped at about 260 characters
-- in total, because the format was designed for 80-column terminals in the 1970s. For A000040,
-- the primes, that is 58 terms. The b-file b000040.txt has 10,000.
--
-- 218,086 of the 400,379 sequences have one, 29 GB between them, and this is where they go. The
-- entry terms stay in `oeis`, which is reloaded whole every day from a 207 MB export; these are
-- crawled slowly from a 29 GB one, so they live in their own table rather than being merged into
-- a cheap daily reload.
--
--     -- The ten-thousandth prime.
--     SELECT value_str FROM datasets.oeis_bfiles WHERE a_number = 40 AND n = 10000
--
-- WHICH TABLE SHOULD YOU USE? If the sequence has a b-file, this one: it is a strict superset of
-- `oeis` for that sequence - same indices, same values, more of them - and the monitor asserts
-- they agree everywhere they overlap. If it does not, `oeis` is all there is.
--
--     -- All the terms of a sequence, whichever table has them.
--     SELECT n, value_str FROM datasets.oeis_bfiles WHERE a_number = 45
--     UNION DISTINCT
--     SELECT n, value_str FROM datasets.oeis WHERE a_number = 45
--       AND a_number NOT IN (SELECT a_number FROM datasets.oeis_bfiles)
--
-- TWO VALUE COLUMNS, for the reason `oeis` has them: the numbers outgrow every integer type, and
-- a b-file goes much further out than an entry does, so it outgrows them far more often. `value`
-- is the number when it fits in 256 bits and NULL when it does not; `value_str` is always exact.
ATTACH TABLE datasets.oeis_bfiles UUID '50e2ed08-ac53-59fb-badb-adb76b0dbbce'
(
    a_number UInt32,                            -- 40 is A000040; see oeis.sql on formatting
    n Int32,                                    -- the sequence's own index, from the b-file itself
    value Nullable(Int256),                     -- NULL means too large, not missing
    value_str String                            -- always exact
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (a_number, n)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
