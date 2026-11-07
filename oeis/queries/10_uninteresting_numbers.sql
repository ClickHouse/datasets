-- The smallest number that is in no sequence at all.
--
-- The counterpart to [`08`](08_interesting_numbers.sql). If the encyclopedia is the record of
-- which integers anyone has found a reason to write down, the first number missing from it is
-- the first boring one — and the old paradox says that being the first boring number is itself
-- interesting enough to fix. It has not been fixed. The blog post that started this in 2009
-- put the number at 11,630; by 2013 it was 14,228; here it is **20,990**.
--
-- The negative side is answered the same way and is far less explored: the largest negative
-- integer in no sequence is only -913.
--
-- This reproduces the two headline numbers from Ben Wiederhake's OEIS fun facts,
-- https://benwiederhake.github.io/oeis-funfacts/, which is where the question comes from. The
-- twenty smallest agree with his list exactly.
--
-- `oeis` holds the terms OEIS publishes in its main data file, which is the first few dozen of
-- each sequence, and that is what "uninteresting" means here: 20,990 never appears near the
-- *start* of any sequence. It appears several hundred times further along, in `oeis_bfiles`.
-- [`12`](12_uninteresting_with_the_bfiles.sql) asks the same question of those too, and the
-- answer moves to 500,753.
SELECT side, number
FROM (
    SELECT 'smallest absent' AS side, toInt64(number) AS number
    FROM numbers(100000)
    WHERE number NOT IN (SELECT value FROM oeis)
    ORDER BY number
    LIMIT 20
    UNION ALL
    SELECT 'largest absent negative' AS side, number
    FROM (SELECT -1 * toInt64(number) - 1 AS number FROM numbers(5000))
    WHERE number NOT IN (SELECT value FROM oeis)
    ORDER BY number DESC
    LIMIT 20
)
ORDER BY side DESC, abs(number);
