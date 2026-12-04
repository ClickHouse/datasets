-- Every file in every binary package of every stable release of Debian, 1.1 buzz (1996) to
-- 13 trixie (2025), with `release` to tell them apart: the same columns, meaning the same things,
-- as debian_binary_files, which is unstable today.
--
-- One architecture per release, the PC one: i386 up to 3.1 sarge, amd64 from 4.0 etch, the first
-- release that had it. Architecture-independent packages (`all`) are in every release. Each
-- release is as it was left: the final point release of an archived release, the current one of
-- a supported release. Not the security archive, -updates or backports.
--
-- `release` is the partition and the front of the key, so one release costs what one release
-- weighs, and the same path in every release - `/bin/ls`, `/usr/bin/ls` from bookworm, after the
-- /usr merge - is a range read per release.
--
-- The 0.939000 .debs of 1996 (half of buzz) are not ar archives, but the control and data
-- tarballs inside are the same, and they are read into the same rows. Their deb_members in
-- debian_binary_release_packages say ['0.939000', 'control.tar.gz', 'data.tar.gz'].
--
-- `sha256` is the content's hash in every release, so a file that did not change between two
-- releases has the same sha256 in both, and the ELF tables (keyed by sha256) describe the release
-- files too, for every object they have.
ATTACH TABLE datasets.debian_binary_release_files UUID 'e579b629-482a-50df-8726-47b5e035187a'
(
    -- The codename: buzz, rex, ... trixie. Its version and date are in
    -- debian_binary_release_packages.
    release LowCardinality(String),
    package LowCardinality(String),
    version String,
    architecture LowCardinality(String),
    member LowCardinality(String),
    path String,
    type LowCardinality(String),
    mode UInt16,
    uid UInt32,
    gid UInt32,
    owner_name LowCardinality(String),
    group_name LowCardinality(String),
    mtime DateTime('UTC'),
    size UInt64,
    link_target String,
    sha256 FixedString(32),
    head String,
    content String CODEC(ZSTD(3))
)
ENGINE = MergeTree
PARTITION BY release
ORDER BY (release, package, version, architecture, member, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
