-- Every line of every text file of every package on CRAN. One row per line.
--
-- About 256 million rows over 25,962 packages: all the R, the C and C++ and Fortran that R
-- packages carry for speed, the Rd help sources, the vignettes, the DESCRIPTION files, the
-- tests. Not the binaries, not the compiled data, not anything over a megabyte - see
-- `cran_files`, which lists what was left out and why.
--
-- `line` is what was between the terminators and nothing else: no trimming, no tab expansion,
-- CRLF normalised to nothing. An empty string is a blank line in the file, not a missing value.
-- `line_number` is 1-based, so it matches what an editor shows.
--
-- Sorted by (package, path, line_number), which is to say the table is CRAN in file order. Every
-- interesting question about a package reads one contiguous range, a whole file reads one
-- smaller range, and the text compresses the way adjacent lines of the same program do.
--
-- Grepping the whole of CRAN is a scan of this column and that is fine at this size - there is
-- no inverted index here, and at 256 million lines there does not need to be one.
ATTACH TABLE datasets.cran_lines UUID 'c44cb130-1f95-50ab-85e2-83e7095b26b9'
(
    package LowCardinality(String),
    version String,
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
ORDER BY (package, path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
