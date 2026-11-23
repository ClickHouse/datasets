-- Every line of every text file of every npm package. One row per line.
--
-- The largest corpus in the collection by some distance, and the one where "a line" is least
-- meaningful without care: a minified bundle is one line of a hundred thousand characters,
-- and there are a great many of them. Filter on `npm_files.language` and on line length
-- before drawing conclusions about how JavaScript is written.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.npm_lines UUID '40878196-a0da-5987-a25c-885931f2f6f4'
(
    name String,
    version String,
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
ORDER BY (name, path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
