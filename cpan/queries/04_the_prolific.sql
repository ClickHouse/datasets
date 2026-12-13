-- The people who wrote CPAN.
--
-- `author` is the PAUSE id, which CPAN puts in the path of every file, so this is provenance
-- rather than inference. Counting lines as well as distributions separates two different kinds
-- of prolific: the authors with hundreds of small modules and the ones carrying a few enormous
-- ones.
SELECT
    author,
    count() AS distributions,
    sum(lines) AS total_lines,
    sum(length(modules)) AS modules,
    arraySlice(arraySort(x -> -x.2, groupArray((distribution, lines))), 1, 3).1 AS largest
FROM cpan_distributions
GROUP BY author
ORDER BY distributions DESC
LIMIT 1000;
