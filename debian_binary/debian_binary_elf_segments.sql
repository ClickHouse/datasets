-- Every program header of every ELF object in debian_binary_elf: readelf -l, one row per segment,
-- with the section-to-segment mapping readelf prints underneath.
--
-- `type` without its PT_ prefix: LOAD, DYNAMIC, INTERP, NOTE, GNU_STACK, GNU_RELRO, GNU_EH_FRAME,
-- GNU_PROPERTY, TLS, PHDR. `flags` is R, W and X as readelf writes them; a LOAD segment that is
-- both W and X is the old-fashioned kind hardening checks flag. `section_names` are the sections
-- that fall inside the segment.
--
-- Relocatable objects (.o, kernel modules) have no segments, so no rows here.
ATTACH TABLE datasets.debian_binary_elf_segments UUID '11a7fa43-2d60-57a6-a2e2-442b19e283a2'
(
    sha256 FixedString(32),
    number UInt32,
    type LowCardinality(String),
    flags LowCardinality(String),
    offset UInt64,
    virtual_address UInt64,
    physical_address UInt64,
    file_size UInt64,
    memory_size UInt64,
    alignment UInt64,
    section_names Array(LowCardinality(String))
)
ENGINE = MergeTree
ORDER BY (sha256, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
