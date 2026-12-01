-- Every file in every binary package of Debian unstable for amd64 - and every directory, symlink,
-- hard link and device node beside them - with the file's bytes in `content`.
--
-- One row per tar member of the .deb, both halves of it: `member = 'data'` is what dpkg
-- installs, with paths as `dpkg -L` prints them (`/usr/bin/sudo`); `member = 'control'` is the
-- package's own metadata and maintainer scripts (`postinst`, `md5sums`, `shlibs`, `triggers`),
-- the code that runs as root at install time.
--
-- `content` is empty for anything that is not a regular file, and CUT AT 1 GiB for the very few
-- that are longer - that is format_binary_max_string_size, the longest String RowBinary will
-- carry. `size` is always the real size and `sha256` always the hash of the whole file, so
-- `size > length(content)` finds the cut ones and `length(content)` costs no more than reading
-- the offsets. `sha256` is the raw 32 bytes, comparable with SHA256(content); `hex()` for the
-- form sha256sum prints. Zero bytes for anything but a regular file.
--
-- `head` is the first 64 bytes of `content`, kept separately so that sorting files by kind does
-- not mean reading the archive: 64 is the whole of an ELF64 header, so
-- `startsWith(head, '\x7fELF')` finds every ELF object and the header fields (class, machine,
-- type) are at fixed offsets within it; `#!` finds the scripts.
--
-- `mode` is the permission bits as tar records them, setuid, setgid and sticky included:
-- `bitAnd(mode, 0o4000)` is written `bitAnd(mode, 2048)`.
ATTACH TABLE datasets.debian_binary_files UUID '8819c4dd-14b4-5b3d-adb2-92d53cf70511'
(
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
ORDER BY (package, version, architecture, member, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
