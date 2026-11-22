-- What is in CRAN's tarballs that this corpus does not contain, and why.
--
-- Every corpus of source code is a filtered thing, and the filter is usually invisible. Here it
-- is not: cran_files has a row for every file in every archive, and `skipped` says what happened
-- to it. Compressed R data, shared objects, PDFs of vignettes and images are `binary`;
-- `too_large` is over a megabyte, which on CRAN means a generated parser or an embedded data
-- table; `not_utf8` is text in an encoding a String column cannot hold without lying.
--
-- The `bytes` column is the honest measure: by file count the skipped share looks small, by
-- bytes it is most of CRAN, because binaries are large and source lines are not.
SELECT
    if(skipped = '', 'read into lines', skipped) AS outcome,
    count() AS files,
    round(100 * count() / (SELECT count() FROM cran_files), 1) AS pct_of_files,
    formatReadableSize(sum(size)) AS bytes,
    round(100 * sum(size) / (SELECT sum(size) FROM cran_files), 1) AS pct_of_bytes
FROM cran_files
GROUP BY outcome
ORDER BY files DESC;
