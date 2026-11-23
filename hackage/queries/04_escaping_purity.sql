-- Where Haskell stops being pure.
--
-- The language's promise is that a function with a pure type cannot perform I/O. The escape
-- hatches are all named so you cannot use one by accident - `unsafePerformIO`, `unsafeCoerce`,
-- `unsafeDupablePerformIO` - and this counts who uses them.
--
-- The answer is interesting in both directions: the absolute numbers are large, and the share
-- of packages is small. Most of the uses are in the handful of libraries that wrap C, allocate
-- memory, or implement a global cache, and everything above them stays honest.
--
-- Matching is on a word boundary around the identifier, so `unsafePerformIO` in a comment or a
-- haddock reference counts the same as a call - a line at a time, the two are not
-- distinguishable. Rows are packages, so one library mentioning it fifty times counts once.
SELECT escape_hatch,
       uniqExact(name) AS packages,
       count() AS lines,
       round(100 * packages / (SELECT count() FROM hackage_packages), 2) AS pct_of_packages
FROM
(
    SELECT name, arrayJoin(extractAll(line,
        '\\b(unsafePerformIO|unsafeDupablePerformIO|unsafeInterleaveIO|unsafeCoerce|unsafeFreeze|unsafeThaw|accursedUnutterablePerformIO)\\b'
    )) AS escape_hatch
    FROM hackage_lines
    WHERE line LIKE '%unsafe%' OR line LIKE '%accursed%'
)
GROUP BY escape_hatch
ORDER BY packages DESC;
