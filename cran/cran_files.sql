-- Every file in every CRAN source tarball, including the ones that did not become lines.
--
-- This is the inventory, and the reason it exists is `skipped`. A corpus of source lines is a
-- filtered thing, and without a record of the filter there is no way to tell a package that
-- ships no R code from one whose code was dropped. Every file in every archive gets a row here;
-- `skipped` says why it has no lines, and is empty for the ones that do.
--
--   (empty)      read, and its lines are in cran_lines
--   binary       holds a NUL byte - .rda, .so, images, compiled help indexes
--   too_large    over 1 MiB, which is a generated file rather than something anyone reads
--   not_utf8     text, but not in an encoding that round-trips through a String column
--
-- `size` is the uncompressed size from the archive header and is recorded for every row,
-- skipped or not, so "how much of CRAN is binary" is a question this table can answer.
ATTACH TABLE datasets.cran_files UUID '5460231f-0abc-54f6-b65c-c35fcd9bcd89'
(
    package LowCardinality(String),
    version String,
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (package, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
