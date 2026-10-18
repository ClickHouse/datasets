-- The keywords attached to each sequence, one row per keyword.
--
-- OEIS tags every entry with a handful of short keywords - `nonn` all terms non-negative, `easy`
-- easy to compute, `core` one of the sequences the encyclopedia is built around, `base` depends
-- on the decimal representation, `tabl` is really a triangle read by rows, `dead` superseded.
-- They are how you ask for a kind of sequence rather than a particular one.
--
--     SELECT keyword, count() FROM datasets.oeis_keywords GROUP BY keyword ORDER BY 2 DESC
--
-- FLAT, NOT AN ARRAY, for the same reason the terms are: `WHERE keyword = 'core'` beats
-- `has(keywords, 'core')` on a sorted column, and a keyword is a fact about a sequence rather
-- than a property of a row.
ATTACH TABLE datasets.oeis_keywords UUID 'd6975f22-da24-5f3c-b47d-fdd9cb2bf189'
(
    keyword LowCardinality(String),
    a_number UInt32
)
ENGINE = MergeTree
PARTITION BY tuple()
-- Keyword first: the question is almost always "which sequences are `core`", not "what is
-- A000040 tagged with".
ORDER BY (keyword, a_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
