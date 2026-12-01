-- One row per binary package of Debian unstable for amd64, from the `Packages` indexes apt
-- reads, with the long descriptions from `Translation-en` joined in and per-package totals from
-- `debian_binary_files`.
--
-- `architecture` is `amd64` or `all`. Architecture-independent packages are in binary-amd64's
-- index as well as in binary-all's, and are listed here once. THE KEY IS (package, version,
-- architecture): a binary can be in sid at two versions at once during a transition, 926 pairs
-- on the day this was written.
--
-- `source` and `source_version` connect a binary to `debian_packages`, the source dataset:
-- `JOIN debian_packages ON package = source AND version = source_version`. They differ from the
-- binary's own name and version more often than not (gcc-15 builds a hundred and forty .debs;
-- a binNMU adds `+b1` to the binary's version and not the source's).
--
-- Relationship fields keep each top-level element as written, alternatives and qualifiers
-- included: `default-mta | mail-transport-agent` is one element.
--
-- `extra` holds every field of the index that has no column of its own, verbatim -
-- `Ghc-Package`, `Build-Ids`, `Gstreamer-Elements`, `Ruby-Versions` and the rest.
ATTACH TABLE datasets.debian_binary_packages UUID '520a3b24-c07f-59a9-bd6d-30c2917f35ae'
(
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
ORDER BY (package, version, architecture)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
