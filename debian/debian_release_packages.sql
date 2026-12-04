-- One row per source package of every stable release of Debian, 1.1 buzz (1996) to 13 trixie
-- (2025): the columns of debian_packages, with `release`, `release_version` and `release_date`
-- in front.
--
-- buzz, rex and bo have no Sources index; theirs is rebuilt from the archive's directory
-- listings and the .dsc files there (listing_sources.py). A package without a .dsc - all of
-- buzz but five, about half of rex - has only package, version, directory and archive_bytes;
-- the rest is empty, as the archive has nothing else to say about it.
ATTACH TABLE datasets.debian_release_packages UUID 'e61c8ac3-ce6d-5a0d-97ce-911dfd436246'
(
    release LowCardinality(String),
    -- '1.1' ... '6.0', then '7' ... '13': sort by release_date, not by this.
    release_version LowCardinality(String),
    -- The day x.0 was released, from the release announcement.
    release_date Date,
    package LowCardinality(String),
    version String,
    component LowCardinality(String),
    format LowCardinality(String),
    section LowCardinality(String),
    priority LowCardinality(String),
    maintainer String,
    uploaders Array(String),
    homepage String,
    vcs_browser String,
    vcs_git String,
    standards_version LowCardinality(String),
    architecture Array(LowCardinality(String)),
    binary Array(String),
    build_depends Array(String),
    build_depends_indep Array(String),
    testsuite Array(LowCardinality(String)),
    directory String,
    archive_bytes UInt64,
    -- Filled in from debian_files once the sources are read, so a package whose tarball never
    -- arrived has zero here and the monitor says so rather than the row quietly lying.
    files UInt32,
    text_files UInt32,
    lines UInt64,
    bytes UInt64
)
ENGINE = MergeTree
PARTITION BY release
ORDER BY (release, package, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
