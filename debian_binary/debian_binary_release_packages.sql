-- One row per binary package of every stable release of Debian, 1.1 buzz (1996) to 13 trixie
-- (2025) - the same columns as debian_binary_packages, with `release`, `release_version` and
-- `release_date` in front. The files are in debian_binary_release_files, on the same key.
--
-- What the indexes of thirty years do not have is empty or zero rather than guessed:
-- - `deb_sha256`: the index has it from sarge (2005); before that it is the hash of the .deb as
--   it was downloaded, which was checked against the index's MD5sum.
-- - `installed_size` from rex (1996, half the packages; all from hamm), `homepage` from lenny,
--   `multi_arch` from wheezy, `tags` from etch. `source` is the package's own name when the
--   index does not say.
-- - `description`: the long text is in the index itself until squeeze and in Translation-en
--   after; both are read.
--
-- Field names in the old indexes are matched case-insensitively (buzz writes `filename:`), and
-- the fields with no column - `msdos-filename` from the days of 8.3 file names, for one - are in
-- `extra` as they are everywhere else.
ATTACH TABLE datasets.debian_binary_release_packages UUID '538c056e-c0fd-574f-abec-d15786bb6a4d'
(
    release LowCardinality(String),
    -- '1.1' ... '3.1', '4.0', '5.0', '6.0', then '7' ... '13': Debian dropped the minor
    -- number with wheezy. Sort by release_date, not by this.
    release_version LowCardinality(String),
    -- The day x.0 was released, from the release announcement.
    release_date Date,
    package LowCardinality(String),
    version String,
    architecture LowCardinality(String),
    component LowCardinality(String),
    source LowCardinality(String),
    source_version String,
    section LowCardinality(String),
    priority LowCardinality(String),
    essential Bool,
    protected Bool,
    multi_arch LowCardinality(String),
    maintainer String,
    homepage String,
    -- Installed-Size as declared by the package, in KiB; an estimate made at build time.
    installed_size UInt64,
    deb_size UInt64,
    deb_sha256 FixedString(32),
    filename String,
    depends Array(String),
    pre_depends Array(String),
    recommends Array(String),
    suggests Array(String),
    enhances Array(String),
    breaks Array(String),
    conflicts Array(String),
    replaces Array(String),
    provides Array(String),
    built_using Array(String),
    static_built_using Array(String),
    tags Array(LowCardinality(String)),
    synopsis String,
    description String,
    extra Map(String, String),
    -- From reading the .deb: its ar members (`debian-binary`, `control.tar.xz`, `data.tar.xz`
    -- in almost every case - the extension says how dpkg-deb compressed it) and totals over
    -- debian_binary_files. A package whose .deb never arrived has entries = 0 here, and the
    -- monitor says so rather than the row quietly lying.
    deb_members Array(LowCardinality(String)),
    entries UInt32,
    files UInt32,
    bytes UInt64,
    truncated_files UInt32
)
ENGINE = MergeTree
PARTITION BY release
ORDER BY (release, package, version, architecture)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
