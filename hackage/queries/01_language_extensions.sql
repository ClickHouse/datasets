-- Which GHC extensions Haskell actually runs on.
--
-- Standard Haskell is a language almost nobody writes. Every file that needs more says so at
-- the top, in a `{-# LANGUAGE ... #-}` pragma, and the set of extensions a package turns on is
-- a fair description of what kind of Haskell it is. This counts the pragmas across the whole
-- archive: how many files ask for each extension, and how many packages.
--
-- One pragma can name several extensions - `{-# LANGUAGE ScopedTypeVariables, RankNTypes #-}`
-- is one line and two answers - so the names are extracted with a regex over the pragma body
-- rather than counted a line at a time. A pragma split across lines is missed, which is the
-- price of a dataset with one row per line; the prevailing style is one pragma per line and
-- the undercount is small.
SELECT extension,
       count() AS files,
       uniqExact(name) AS packages,
       round(100 * packages / (SELECT count() FROM hackage_packages), 1) AS pct_of_packages
FROM
(
    SELECT name, path,
           arrayJoin(extractAll(extractGroups(line, '\\{-#\\s*LANGUAGE\\s+(.*?)#-\\}')[1],
                                '[A-Za-z][A-Za-z0-9_'']*')) AS extension
    FROM hackage_lines
    WHERE line LIKE '%LANGUAGE%' AND match(line, '\\{-#\\s*LANGUAGE\\s')
)
GROUP BY extension
ORDER BY files DESC
LIMIT 1000;
