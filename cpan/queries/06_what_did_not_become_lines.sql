-- What is in CPAN's archives that this corpus does not contain, and why.
--
-- Every file in every archive has a row in cpan_files, and `skipped` says what happened to it.
-- Compiled test fixtures, images in documentation, the occasional vendored library tarball and
-- a long tail of text that is not UTF-8 - CPAN is old enough that Latin-1 source files are a
-- real category rather than a curiosity.
SELECT
    if(skipped = '', 'read into lines', skipped) AS outcome,
    count() AS files,
    round(100 * count() / (SELECT count() FROM cpan_files), 1) AS pct_of_files,
    formatReadableSize(sum(size)) AS bytes,
    round(100 * sum(size) / (SELECT sum(size) FROM cpan_files), 1) AS pct_of_bytes
FROM cpan_files
GROUP BY outcome
ORDER BY files DESC;
