-- Every line of every text file of every source package in Debian unstable. One row per line.
--
-- This is the curated stack rather than a registry's long tail: the C, C++, Rust, Go, Java,
-- Python and shell that a general-purpose operating system is actually assembled from, at the
-- versions Debian chose, with Debian's own packaging beside each one.
--
-- `archive` says which tarball a line came from - see `debian_files`. `upstream` is the
-- project's own release; `debian` is the distribution's work, which is where the patches,
-- changelogs and build rules live.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.debian_lines UUID 'ed78ba7b-80e8-5fa1-9deb-fe01683a70b1'
(
    package LowCardinality(String),
    version String,
    archive LowCardinality(String),
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
ORDER BY (package, archive, path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
