-- Every file of every source package of every stable release of Debian, buzz to trixie - the
-- same columns as debian_files, with `release` in front. A file that is not text (`skipped`) is
-- here and not in debian_release_lines.
--
-- Before hamm (1998) a source package was a tarball and a .diff.gz with no .dsc, and buzz names
-- them `<name>-<version>.tar.gz`; such a tarball is `archive = 'native'`, whether it is the
-- upstream release or the Debian tree - the archive does not say which.
ATTACH TABLE datasets.debian_release_files UUID 'cebd14f2-5463-57cd-b60c-1759144d8756'
(
    release LowCardinality(String),
    package LowCardinality(String),
    version String,
    archive LowCardinality(String),
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
PARTITION BY release
ORDER BY (release, package, archive, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
