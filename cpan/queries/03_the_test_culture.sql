-- How much of CPAN is tests.
--
-- Perl's testing culture is its most distinctive habit - CPAN had a universal test protocol and
-- a network of machines running every distribution against every Perl before most ecosystems
-- had a test runner at all. This measures it: for each distribution, the share of its lines
-- that live under t/ or xt/.
--
-- Read the distribution of the percentage rather than the top of it. A third of a distribution
-- being tests is unremarkable here; in most registries it would be exceptional.
SELECT
    multiIf(pct = 0, 'no tests',
            pct < 10, 'under 10%',
            pct < 25, '10-25%',
            pct < 50, '25-50%',
            pct < 75, '50-75%',
            'over 75%') AS share_of_lines_that_are_tests,
    count() AS distributions,
    bar(count(), 0, 15000, 50) AS distribution
FROM (
    SELECT
        distribution,
        round(100 * sumIf(lines, path LIKE 't/%' OR path LIKE 'xt/%') / greatest(1, sum(lines))) AS pct
    FROM cpan_files
    WHERE skipped = ''
    GROUP BY distribution
)
GROUP BY share_of_lines_that_are_tests
ORDER BY min(pct);
