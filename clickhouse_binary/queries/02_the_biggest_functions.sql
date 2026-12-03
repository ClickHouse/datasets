-- The largest functions and objects in the newest ClickHouse release, demangled.
--
-- Sizes come straight from the symbol table, so this reads one binary's symbols, not its bytes.
-- The biggest are rarely the clever ones: they are static tables - the ICU data, the time-zone
-- database, the dictionaries of the text functions, all compressed into `.rodata` - and the
-- template instantiations the compiler unrolled for every combination of column types.
-- `demangle()` is an introspection function, hence the setting; Rust symbols (`_R...`) are
-- left as they are.
SELECT
    formatReadableSize(size) AS readable_size,
    section,
    substring(demangle(symbol), 1, 160) AS name
FROM clickhouse_binary_symbols
WHERE (version_major, version_minor, version_patch, version_addendum, arch) = (
    SELECT version_major, version_minor, version_patch, version_addendum, arch
    FROM clickhouse_binary_versions WHERE arch = 'amd64'
    ORDER BY version_major DESC, version_minor DESC, version_patch DESC, version_addendum DESC LIMIT 1)
  AND offset IS NOT NULL  -- in the file: not .bss, which is only reserved at load time
ORDER BY size DESC
LIMIT 30
SETTINGS allow_introspection_functions = 1;
