-- Every entry of the dynamic section of every ELF object in debian_binary_elf: readelf -d.
--
-- `tag` without its DT_ prefix (NEEDED, SONAME, RUNPATH, FLAGS_1, GNU_HASH, VERNEED, ...), or the
-- value in hex when it has none. `string` is filled for the tags whose value is a string: NEEDED,
-- SONAME, RPATH, RUNPATH, and the Solaris FILTER and AUXILIARY. The table ends at the first NULL
-- entry, as the dynamic linker's reading does.
--
-- The common questions already have columns in debian_binary_elf (needed, soname, rpath,
-- runpath, bind_now, textrel); this is for the rest, and for the order the entries come in -
-- the order of NEEDED is the order of the search.
ATTACH TABLE datasets.debian_binary_elf_dynamic UUID '369cbd5e-eb3f-5c02-8f9f-1feda8c6bf87'
(
    sha256 FixedString(32),
    number UInt32,
    tag LowCardinality(String),
    value UInt64,
    string String
)
ENGINE = MergeTree
ORDER BY (sha256, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
