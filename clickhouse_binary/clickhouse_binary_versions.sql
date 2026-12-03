-- One row per ClickHouse binary in clickhouse_binary_bytes: where it came from, its size and hash,
-- its symbol totals, and its ELF metadata - the section and segment tables in full.
--
-- `version` is the version as the package or image tag spells it; the four numbers are the same
-- version parsed (a three-part version such as 18.14.12 or 1.1.54318 has addendum 0).
-- `source` is `apt` (packages.clickhouse.com, the live repository or its repo-archive of the old
-- Yandex tree) or `docker` (an image only Docker Hub has); `channels` lists every apt channel the
-- package was in - stable, lts, prestable, testing - or `docker`.
--
-- `mtime` is the binary's modification time inside the package: the build time, near enough.
--
-- `symbols` counts every named symbol (sections and file names excluded), `sized_symbols` those
-- with a size, `symbols_bytes` the sum of those sizes (aliases counted each time), and
-- `bytes_with_symbol` the bytes of the file that some symbol covers - which is
-- countIf(symbol != '') over the binary's rows in clickhouse_binary_bytes.
--
-- `sections` is the section header table in order, index 0 (the null section) included, so
-- sections.name[i + 1] is section number i. `segments` is the program header table.
ATTACH TABLE datasets.clickhouse_binary_versions UUID '62e608d5-9604-50ae-bb28-54136ed5f826'
(
    version_major UInt8,
    version_minor UInt8,
    version_patch UInt32,
    version_addendum UInt32,
    arch Enum8('amd64' = 1, 'arm64' = 2),
    version String,
    source LowCardinality(String),
    channels Array(LowCardinality(String)),
    package LowCardinality(String),
    url String,
    package_size UInt64,
    -- `sha256:` and the .deb's SHA256, or the Docker image's manifest digest.
    package_digest String,
    -- clickhouse, or clickhouse-server for the releases of 2016-2017
    file_name LowCardinality(String),
    mtime DateTime('UTC'),
    file_size UInt64,
    sha256 FixedString(32),
    elf_type LowCardinality(String),
    machine LowCardinality(String),
    osabi LowCardinality(String),
    abi_tag LowCardinality(String),
    entry UInt64,
    flags UInt32,
    build_id String,
    -- ClickHouse's own integrity hash of its code, from .clickhouse.hash or .note.ClickHouse.hash
    clickhouse_hash String,
    interpreter String,
    needed Array(String),
    comment Array(String),
    gold_version String,
    symbol_source LowCardinality(String),
    symbols UInt32,
    sized_symbols UInt32,
    functions UInt32,
    symbols_bytes UInt64,
    bytes_with_symbol UInt64,
    sections Nested(
        name LowCardinality(String),
        type LowCardinality(String),
        flags UInt64,
        address UInt64,
        offset UInt64,
        size UInt64),
    segments Nested(
        type LowCardinality(String),
        flags UInt32,
        offset UInt64,
        vaddr UInt64,
        filesz UInt64,
        memsz UInt64,
        align UInt64)
)
ENGINE = MergeTree
ORDER BY (version_major, version_minor, version_patch, version_addendum, arch)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
