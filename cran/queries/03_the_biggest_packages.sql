-- The largest packages on CRAN, and what they are large with.
--
-- Read the last two columns against each other. A package that is mostly R is a big library; one
-- that is mostly C or C++ is usually an R interface to something that already existed - a
-- solver, a database client, a compression format - vendored in whole. The really large ones are
-- almost never large in R.
SELECT
    p.package,
    p.version,
    p.lines,
    p.text_files AS files,
    formatReadableSize(p.bytes) AS source_size,
    arrayStringConcat(arraySlice(arrayMap(x -> x.1, arraySort(x -> -x.2, l.by_language)), 1, 3), ', ')
        AS mostly
FROM cran_packages AS p
INNER JOIN (
    SELECT package, groupArray((language, lines)) AS by_language
    FROM (SELECT package, language, sum(lines) AS lines FROM cran_files
          WHERE skipped = '' AND language != '' GROUP BY package, language)
    GROUP BY package
) AS l ON l.package = p.package
ORDER BY p.lines DESC
LIMIT 1000;
