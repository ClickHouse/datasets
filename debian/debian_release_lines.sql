-- Every line of every text file of every source package of every stable release of Debian,
-- 1.1 buzz (1996) to 13 trixie (2025), with `release` to tell them apart: the same columns,
-- meaning the same things, as debian_lines, which is unstable today.
--
-- `release` is the partition and the front of the key, so one release costs what it weighs, and
-- the same file in eighteen releases is eighteen range reads. Each release is as it was left:
-- the final point release of an archived release, the current one of a supported release.
ATTACH TABLE datasets.debian_release_lines UUID 'c715cc5a-f852-5fd2-8745-3543e9921c11'
(
    release LowCardinality(String),
    package LowCardinality(String),
    version String,
    archive LowCardinality(String),
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
PARTITION BY release
ORDER BY (release, package, archive, path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
