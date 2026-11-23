-- Every line of both Homebrew taps. One row per line.
--
-- Sixteen thousand build recipes written in Ruby, which is what makes this corpus different
-- from the rest: it is not a sample of how people write software, it is a near-complete
-- record of how one community describes BUILDING other people's software. Every `configure`
-- flag anybody needed on macOS is in here.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.homebrew_lines UUID 'f9610c4a-4444-5616-b3b4-2a968e087511'
(
    tap LowCardinality(String),
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
ORDER BY (tap, path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
