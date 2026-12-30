-- The records of the encyclopedia: the longest sequence, the shortest, the biggest number in
-- it and the most common one.
--
-- From the rest of Ben Wiederhake's OEIS fun facts,
-- https://benwiederhake.github.io/oeis-funfacts/, reproduced here as one query.
--
-- The two extreme terms are the reason this uses `value_str` rather than `value`. `value` is
-- an Int256, which tops out at 77 digits, and 2,006 of the 17.8 million terms are larger than
-- that and arrive as NULL. Sorting on it gives a confident and wrong answer — a 77-digit term
-- from A077585 — while the real record is 285 digits long and sits in A119555. For anything
-- near the top of the range, sort by length first and the string second.
SELECT 'longest sequence' AS record,
       concat('A', leftPad(toString(argMax(a_number, terms)), 6, '0')) AS sequence,
       toString(max(terms)) AS value
FROM (SELECT a_number, count() AS terms FROM oeis GROUP BY a_number)
UNION ALL
SELECT 'first sequence with one term',
       concat('A', leftPad(toString(min(a_number)), 6, '0')), '1'
FROM (SELECT a_number FROM oeis GROUP BY a_number HAVING count() = 1)
UNION ALL
-- Ordered rather than argMax: several terms share the record digit count, and among equal
-- lengths the larger number is the one that sorts later as a string. argMax would pick one of
-- the ties arbitrarily and the answer would move between runs.
SELECT 'largest term',
       concat('A', leftPad(toString(a_number), 6, '0')),
       concat(toString(length(value_str)), ' digits')
FROM oeis WHERE NOT startsWith(value_str, '-')
ORDER BY length(value_str) DESC, value_str DESC LIMIT 1
UNION ALL
SELECT 'most negative term',
       concat('A', leftPad(toString(a_number), 6, '0')),
       concat(toString(length(value_str) - 1), ' digits')
FROM oeis WHERE startsWith(value_str, '-')
ORDER BY length(value_str) DESC, value_str DESC LIMIT 1
UNION ALL
SELECT 'most common term', '', concat(toString(argMax(value, n)), ' appears ', toString(max(n)), ' times')
FROM (SELECT value, count() AS n FROM oeis WHERE value IS NOT NULL GROUP BY value)
UNION ALL
SELECT 'terms too large for Int256', '', toString(countIf(value IS NULL)) FROM oeis;
