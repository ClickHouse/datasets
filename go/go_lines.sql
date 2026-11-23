-- Every line of every text file of every Go module. One row per line.
--
-- Go, and what Go carries with it: the YAML of its deployment manifests, the protobuf its
-- RPC is defined in, and the enormous generated SDKs that make cloud providers' APIs
-- callable.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value. Go files
-- are gofmt'd by near-universal convention, so leading whitespace here is TABS, and counting
-- indentation works in a way it does not for most languages.
ATTACH TABLE datasets.go_lines UUID 'dc6cb600-644f-517a-88d8-46aa4cbab22f'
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
