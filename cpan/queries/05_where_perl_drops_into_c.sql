-- The distributions that leave Perl for C.
--
-- XS is Perl's foreign function interface, and a .xs file is C with a Perl-aware preprocessor
-- on top. A distribution that has one is doing something Perl cannot do fast enough or cannot
-- do at all: talking to a library, or being a parser, or being a numeric kernel.
--
-- The ratio in the last column is the interesting part. A thin binding is nearly all C with a
-- few hundred lines of Perl around it; a numeric library is the other way about.
SELECT
    distribution,
    version,
    sumIf(lines, language = 'Perl') AS perl_lines,
    sumIf(lines, language IN ('C', 'C++')) AS c_lines,
    countIf(path LIKE '%.xs') AS xs_files,
    round(sumIf(lines, language IN ('C', 'C++')) / greatest(1, sumIf(lines, language = 'Perl')), 2)
        AS c_per_perl_line
FROM cpan_files
WHERE skipped = ''
GROUP BY distribution, version
HAVING xs_files > 0 AND c_lines > 2000
ORDER BY c_lines DESC
LIMIT 1000;
