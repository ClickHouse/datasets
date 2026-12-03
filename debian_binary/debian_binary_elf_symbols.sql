-- Every symbol of every symbol table of every ELF object in debian_binary_elf: readelf -s -W,
-- with the GNU version of each dynamic symbol resolved to its name.
--
-- `table` is the section the symbol is in: .dynsym, what the dynamic linker sees, or .symtab,
-- the full table that `strip` removes - so a shipped binary usually has only the first, and a
-- .o, a .a member or a -dbg file has the second. `number` is the symbol's index; 0 is the null
-- symbol, kept so that relocations' symbol indexes line up.
--
-- `type` (FUNC, OBJECT, NOTYPE, SECTION, FILE, TLS, GNU_IFUNC), `bind` (LOCAL, GLOBAL, WEAK,
-- GNU_UNIQUE) and `visibility` (DEFAULT, HIDDEN, PROTECTED, INTERNAL) without their prefixes.
-- `section` is the name of the section the symbol is defined in, or UND for one it imports,
-- ABS, COMMON. `size` is the symbol's own, the ELF symbol size table: for a function, its code
-- in bytes.
--
-- `version` is from .gnu.version: for an import, the version it needs (memcpy at GLIBC_2.14);
-- for a definition, the one it provides. `version_hidden` is readelf's single '@' as against
-- '@@' - a non-default version, kept for old binaries.
--
-- Names are as stored, mangled; demangle() turns C++ and Rust ones back into what was written.
-- The bloom filter makes looking a name up across the whole archive cheap:
--     SELECT ... FROM debian_binary_elf_symbols WHERE name = 'gets' AND section = 'UND'
ATTACH TABLE datasets.debian_binary_elf_symbols UUID '6710cc43-ff60-5344-b094-4f0de4516960'
(
    sha256 FixedString(32),
    table LowCardinality(String),
    number UInt32,
    name String,
    value UInt64,
    size UInt64,
    type LowCardinality(String),
    bind LowCardinality(String),
    visibility LowCardinality(String),
    section LowCardinality(String),
    version LowCardinality(String),
    version_hidden Bool,
    INDEX name_bloom name TYPE bloom_filter(0.01) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (sha256, table, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
