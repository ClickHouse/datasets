-- Every symbol of every ClickHouse binary in clickhouse_binary_bytes: where it starts in the file
-- and how long it is.
--
-- `offset` is the position in the FILE, comparable with clickhouse_binary_bytes.offset;
-- `address` is the virtual address the symbol table records. They differ by the section's load
-- address. `offset` is NULL for a symbol that occupies no bytes of the file: .bss and .tbss
-- variables, absolute symbols, and the libc functions the dynamically linked releases before 20.x
-- imported (`section = '*UND*'`).
--
-- `type`, `bind` and `visibility` are ELF's (FUNC, OBJECT, NOTYPE...; GLOBAL, WEAK, LOCAL;
-- DEFAULT, HIDDEN...). They are empty for the 26.x binaries, whose `.clickhouse.symbols` section
-- keeps only address, size and name. Which table a binary's symbols came from is
-- clickhouse_binary_versions.symbol_source - and it matters: `.dynsym`, all there is before 23.x,
-- holds the exported symbols only, a third to a half of what `.symtab` holds.
--
-- `symbol` is mangled; demangle(symbol) with allow_introspection_functions = 1.
ATTACH TABLE datasets.clickhouse_binary_symbols UUID '12a2b114-7aa5-5a3a-bc83-bccd96996ce7'
(
    version_major UInt8,
    version_minor UInt8,
    version_patch UInt32,
    version_addendum UInt32,
    arch Enum8('amd64' = 1, 'arm64' = 2),
    symbol String CODEC(ZSTD(3)),
    type LowCardinality(String),
    bind LowCardinality(String),
    visibility LowCardinality(String),
    section LowCardinality(String),
    address UInt64,
    size UInt64,
    offset Nullable(UInt64)
)
ENGINE = MergeTree
ORDER BY (version_major, version_minor, version_patch, version_addendum, arch, address, symbol)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
