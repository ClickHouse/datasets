-- One row per DWARF compilation unit of every ELF object in debian_binary_elf that carries debug
-- information: the source file it was compiled from, the directory, the compiler and its flags,
-- and the language.
--
-- Most of Debian is stripped - the debug symbols are in a separate archive - so these come from
-- the -dbg packages, unstripped binaries and the debug sections of objects in static libraries.
-- `producer` is DW_AT_producer, which for GCC carries the compiler's command line flags: 'GNU C17
-- 15.3.1 20260627 -U _FORTIFY_SOURCE -mthumb -mfloat-abi=soft -march=armv7-a -g -O3 -Os ...'.
-- `language` is the DW_LANG name without its prefix (C11, C_plus_plus_14, Go, D, Rust), or hex
-- for a vendor code.
--
-- `tag` is the top DIE: compile_unit, or skeleton_unit/type_unit. dwz's partial units, shared
-- DIEs that compile units import, are left out. Strings that dwz moved into a companion file
-- (DW_FORM_GNU_strp_alt) are in another package and come out empty.
ATTACH TABLE datasets.debian_binary_elf_dwarf_units UUID '479ade6f-21d0-51a8-9604-778fb4e4735b'
(
    sha256 FixedString(32),
    offset UInt64,
    version UInt16,
    tag LowCardinality(String),
    address_size UInt8,
    name String,
    directory String,
    producer LowCardinality(String),
    language LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (sha256, offset)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
