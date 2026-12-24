-- The same question as [`11`](11_uninteresting_numbers.sql), asked of the whole encyclopedia
-- rather than the front of it, and the answer moves by a factor of twenty-four.
--
-- `oeis` holds what OEIS ships in its main data file, which is the first few dozen terms of
-- each sequence. That is what "the first uninteresting number is 20,990" is actually a
-- statement about: 20,990 never appears *near the start* of a sequence. It appears 700 times
-- further along, in `oeis_bfiles` - the b-files, where a sequence is extended to as many
-- terms as anyone has computed, 265,738,532 of them here.
--
-- Count those too and the smallest integer in no sequence anywhere is **500,753**. The
-- density is the more striking number: of the first million integers, 670,804 are missing
-- from the main terms and only **3,824** are missing once the b-files are included. Two
-- thirds of small integers look uninteresting until you read past the first line of each
-- sequence, and then 99.6% of them are interesting after all.
--
-- This is a lower bound and it will rise. The b-file crawl runs at the one request per ten
-- seconds oeis.org's robots.txt asks for, and has 64,049 of the 400,379 sequences so far -
-- 16%. Every batch that lands can only remove numbers from this list, never add one.
SELECT number AS uninteresting
FROM numbers(2000000)
WHERE number NOT IN (SELECT value FROM oeis)
  AND number NOT IN (SELECT value FROM oeis_bfiles WHERE value BETWEEN 0 AND 2000000)
ORDER BY number
LIMIT 1000;
