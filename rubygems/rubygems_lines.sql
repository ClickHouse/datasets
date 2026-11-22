-- Every line of every text file of every gem, at its newest live version. One row per line.
--
-- Ruby, and what Ruby packages carry with it: the gemspec that declares each gem, the Rakefile
-- that builds it, ERB templates, and the C of the native extensions that gems drop into when
-- Ruby is not fast enough.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.rubygems_lines UUID 'c542f060-641d-5966-95ab-b7941b95e141'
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
