-- What a Perl distribution is actually made of, by the line.
--
-- Three things share the archive and only one of them is Perl. POD - Perl's documentation
-- format - is written inline in the .pm files and also in .pod files of its own, so the Perl
-- figure here includes a great deal of prose. The C is XS, the glue that lets a module call a
-- library, and it is why CPAN has a compiler dependency at all.
--
-- The aliases avoid the column names deliberately: `sum(lines) AS lines` would make every later
-- mention of `lines` refer to the aggregate rather than the column.
WITH (SELECT sum(lines) FROM cpan_files WHERE skipped = '') AS cpan_total
SELECT
    language,
    count() AS files,
    sum(lines) AS total_lines,
    round(100 * sum(lines) / cpan_total, 1) AS pct_of_cpan,
    uniqExact(distribution) AS distributions
FROM cpan_files
WHERE skipped = '' AND language != ''
GROUP BY language
ORDER BY total_lines DESC
LIMIT 1000;
