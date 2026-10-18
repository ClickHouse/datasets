-- The Online Encyclopedia of Integer Sequences, one row per term.
--
-- Neil Sloane started collecting integer sequences on punched cards in 1964. Sixty years later
-- the OEIS holds 400,379 of them and is the reference work of its field: if a sequence of
-- integers has ever been written down by anyone, this is where you find out what it was.
--
--     -- Which sequences begin 1, 1, 2, 5, 14, 42?
--     SELECT a_number, groupArray(value_str) AS first_terms
--     FROM datasets.oeis WHERE n < 6
--     GROUP BY a_number
--     HAVING first_terms = ['1','1','2','5','14','42']
--
-- FLAT, NOT NESTED. The source publishes a sequence as one line of comma-separated terms, and
-- every tool that has ever loaded it has made an array column. A row per term instead: it makes
-- "the 40th term of every sequence" an ordinary WHERE rather than an arrayElement, lets the
-- sort key do the work, and means a query for one term of one sequence reads one granule
-- instead of a whole array.
--
-- TWO VALUE COLUMNS, BECAUSE THE NUMBERS OUTGROW ANY INTEGER TYPE. Of the 17,807,561 terms here,
-- 17,805,555 fit in an Int256 and 2,006 do not - the longest is 285 digits. `value` is the
-- number when it fits and NULL when it does not; `value_str` is always exact. Arithmetic goes
-- through `value`; equality, prefix matching and anything that must never be wrong goes through
-- `value_str`.
--
--     -- The terms no integer type can hold.
--     SELECT a_number, n, length(value_str) AS digits FROM datasets.oeis
--     WHERE value IS NULL ORDER BY digits DESC LIMIT 10
ATTACH TABLE datasets.oeis UUID '24963fb8-fd92-5a5a-8b7a-6ab26415f1cc'
(
    -- The numeric part of the A-number: 40 is A000040, the primes. Stored as an integer because
    -- it sorts, joins and compresses as one; format it back with
    -- concat('A', leftPad(toString(a_number), 6, '0')).
    a_number UInt32,
    -- The sequence's own index, NOT the position in the list. Most sequences are offset 1 and a
    -- few hundred thousand start at 0, but the offset is a property of the sequence - A000040 is
    -- 1-indexed because there is no zeroth prime, while A000004 starts at 0 - so this is taken
    -- from the %O line of the entry and is the n in a(n). It can be negative.
    n Int32,
    -- The term, when it fits in 256 bits: -57896044618658097711785492504343953926634992332820
    -- 282019728792003956564819968 to one less than its positive counterpart. NULL means the
    -- number is larger than that, not that the term is missing - 0.0113% of them are.
    value Nullable(Int256),
    -- The term exactly as published, always. The only column that is never lossy.
    value_str String
)
ENGINE = MergeTree
-- Eighteen million rows is one small table and the A-number range is dense, so no partitioning:
-- the sort key alone puts a sequence's terms next to each other, which is every query.
PARTITION BY tuple()
ORDER BY (a_number, n)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
