-- Every line of every text file of every distribution on CPAN. One row per line.
--
-- Thirty-odd years of Perl: the modules themselves, their POD documentation, their tests - and
-- CPAN's test culture means the tests are a large fraction of it - the Makefile.PL and Build.PL
-- that decide how each one installs, and the Changes files that record what happened.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.cpan_lines UUID 'fc1740d7-24e5-58a0-a037-b2e956a75705'
(
    distribution String,
    version String,
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
ORDER BY (distribution, version, path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
