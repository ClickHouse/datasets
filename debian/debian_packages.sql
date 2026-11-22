-- One row per source package in Debian unstable, from the `Sources` indexes the archive
-- publishes for apt. This is the list `apt-get source` works from.
--
-- Source packages, not binary ones. `src:gcc-15` is one row here and produces a hundred and
-- forty `.deb`s; `binary` lists the names of those. The distinction is the whole point of this
-- dataset - a binary package has no source in it, and the source package is where the code is.
--
-- Unstable (sid), because it is the one suite that has everything: stable is a frozen subset,
-- testing is sid minus whatever is currently broken. `component` keeps main apart from
-- contrib, non-free and non-free-firmware, which matter for licensing - main is DFSG-free by
-- definition and the others are not.
--
-- A SOURCE PACKAGE CAN BE IN SID AT SEVERAL VERSIONS AT ONCE, so the key is (package, version)
-- and not package. The index lists every source version still needed by a binary present in the
-- suite - a transition half finished, an old library whose reverse dependencies have not been
-- rebuilt - and on the day this was written 1,527 of 42,365 source packages were there two or
-- three times over: acl at 2.3.2-2, 2.3.2-3 and 2.4.0-1 together. Keeping all of them is not a
-- choice to include history, it is what sid currently offers; dropping any would be discarding
-- source Debian ships today.
--
-- `format` says how the source is packaged, and it determines what is in `debian_files`:
--
--   3.0 (quilt)    upstream .orig.tar.* plus a .debian.tar.xz holding only debian/ - 42,371
--   3.0 (native)   one tarball, debian/ included, for software Debian itself maintains - 840
--   1.0            the old form: .orig.tar.gz plus a .diff.gz patch, or a single tarball - 161
--
-- Build dependencies keep their architecture and profile qualifiers exactly as declared:
-- `libssl-dev (>= 3.0) [!hurd-any] <!nocheck>` arrives as one array element, because the
-- qualifiers are what make the field mean anything.
ATTACH TABLE datasets.debian_packages UUID 'b9cf205c-309b-53e5-b152-a8256d23d1b2'
(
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
ORDER BY (package, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
