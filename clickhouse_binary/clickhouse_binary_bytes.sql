-- Every byte of the ClickHouse server binary, for every version ever packaged, one row per byte.
--
-- A (version, arch) is one binary: `clickhouse`, the multi-call executable, from 1.1.54318 (2017)
-- on, and `clickhouse-server` before that. `offset` runs from 0 to the file's size minus one
-- without a gap, so `count()` of a binary is its size in bytes and the bytes in offset order are
-- the file - `clickhouse_binary_versions.sha256` is the hash of exactly that.
--
-- `symbol` is the symbol whose [offset, offset + size) covers the byte, mangled, as the binary's
-- own symbol table spells it (`demangle()` makes it readable, with
-- allow_introspection_functions = 1); empty where no symbol covers it - headers, padding,
-- unwind tables, debug sections, and code the table does not name. Where symbols overlap the
-- smallest wins (see the README for the tie-break). `section` is the ELF section the byte is in,
-- or `[ELF header]`, `[program headers]`, `[section headers]`, or empty for padding between
-- sections.
--
-- Each binary is a partition of its own, so a query for one version reads that version and
-- nothing else, and the primary key then finds an offset range within it.
ATTACH TABLE datasets.clickhouse_binary_bytes UUID '3329d8b3-aedd-5edd-bcc7-c71ce6d755e7'
(
    version_major UInt8,
    version_minor UInt8,
    version_patch UInt32,
    version_addendum UInt32,
    arch Enum8('amd64' = 1, 'arm64' = 2),
    offset UInt64 CODEC(Delta(8), ZSTD(3)),
    byte UInt8 CODEC(ZSTD(3)),
    symbol LowCardinality(String),
    section LowCardinality(String)
)
ENGINE = MergeTree
PARTITION BY (version_major, version_minor, version_patch, version_addendum, arch)
ORDER BY (version_major, version_minor, version_patch, version_addendum, arch, offset)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
