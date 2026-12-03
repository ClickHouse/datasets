-- Every section header of every ELF object in debian_binary_elf: readelf -S, one row per section.
--
-- `number` is the section's index in the header table, 0 being the null section. `type` is the
-- name without its SHT_ prefix (PROGBITS, NOBITS, SYMTAB, DYNSYM, RELA, NOTE, GNU_HASH, ...), or
-- the value in hex when it has none - processor-specific types of machines pyelftools does not
-- know. `flag_letters` are readelf's: W write, A alloc, X execute, M merge, S strings, I info,
-- L link order, O OS-specific, G group, T TLS, C compressed, E exclude; `flags` is the raw word.
--
-- `offset` and `size` are where the section's bytes are in the object, so for an object that is
-- a file, its section's bytes are a substring of debian_binary_files.content:
--     SELECT substring(f.content, s.offset + 1, s.size) FROM debian_binary_elf_sections AS s
--     JOIN debian_binary_files AS f USING (sha256) WHERE s.name = '.comment' ...
-- NOBITS sections (.bss, .tbss) have a size but no bytes in the file.
ATTACH TABLE datasets.debian_binary_elf_sections UUID '611739cd-cac0-5d1d-93d9-84d0f5a0ca1f'
(
    sha256 FixedString(32),
    number UInt32,
    name LowCardinality(String),
    type LowCardinality(String),
    flags UInt64,
    flag_letters LowCardinality(String),
    address UInt64,
    offset UInt64,
    size UInt64,
    entry_size UInt64,
    alignment UInt64,
    link UInt32,
    info UInt32
)
ENGINE = MergeTree
ORDER BY (sha256, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
