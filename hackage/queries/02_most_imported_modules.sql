-- The real standard library of Haskell, by what gets imported.
--
-- `base` is the only package every Haskell program depends on, but it is not what people reach
-- for: the modules below are the ones actually named in import lines across the archive, and
-- the top of the list is mostly not base at all. `Data.Text` and `Data.Map` beating `Data.List`
-- is the whole history of Haskell's string problem in two rows.
--
-- Counted by distinct packages rather than by lines, because one package importing Data.Map in
-- two hundred modules says less than two hundred packages importing it once.
SELECT module,
       uniqExact(name) AS packages,
       count() AS import_lines,
       round(100 * packages / (SELECT count() FROM hackage_packages), 1) AS pct_of_packages
FROM
(
    SELECT name,
           extractGroups(line, '^import\\s+(?:qualified\\s+)?([A-Z][A-Za-z0-9_.'']*)')[1] AS module
    FROM hackage_lines
    WHERE startsWith(line, 'import ') AND match(line, '^import\\s+(qualified\\s+)?[A-Z]')
)
WHERE module != ''
GROUP BY module
ORDER BY packages DESC
LIMIT 1000;
