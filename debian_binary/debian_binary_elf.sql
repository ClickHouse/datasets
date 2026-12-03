-- One row per distinct ELF object in the archive: every ELF file in debian_binary_files, every
-- ELF member of a static library (.a), and every compressed kernel module (.ko.xz), decompressed.
-- What readelf -h -l -d -n -V and checksec would say about it, read without running anything.
--
-- KEYED BY CONTENT. `sha256` is the SHA-256 of the object's bytes, so it joins to
-- debian_binary_files.sha256 for a file, and to debian_binary_archive_members.sha256 for a .o
-- inside a .a or the module inside a .ko.xz. Identical bytes are one row however many packages
-- ship them - 167,908 distinct ELF files of 197,338. To get from a package to its objects:
--     SELECT f.path, e.* FROM debian_binary_files AS f JOIN debian_binary_elf AS e USING (sha256)
--     WHERE f.package = 'coreutils' AND f.member = 'data'
--
-- `error` is empty when everything below was read. Otherwise it says what was not - a malformed
-- section, a symbol table that runs past the end, the 300-second budget - and the row (and the
-- rows of the detail tables) hold what was read before that. `truncated` marks the objects of
-- the few files cut at 1 GiB in debian_binary_files; their tail is not there to read.
--
-- The detail tables are debian_binary_elf_sections, _segments, _dynamic, _symbols, _notes and
-- _dwarf_units; the columns here are the facts worth having on one row:
--
--   class, byte_order, osabi, type, machine   the ELF header (`type` DYN is both shared libraries
--                                             and PIE executables; `pie` tells them apart)
--   interpreter                               PT_INTERP, e.g. /lib64/ld-linux-x86-64.so.2
--   soname, needed, rpath, runpath            from the dynamic section
--   version_needs                             (library, version) pairs required, e.g.
--                                             ('libc.so.6', 'GLIBC_2.34') - the minimum glibc
--   version_defs                              versions this object defines, for libraries
--   build_id                                  NT_GNU_BUILD_ID, hex - the key of debuginfod and of
--                                             /usr/lib/debug/.build-id/xx/yyyy.debug
--   debuglink, debugaltlink                   .gnu_debuglink and dwz's .gnu_debugaltlink file names
--   abi_tag                                   NT_GNU_ABI_TAG, the minimum kernel ('Linux 3.2.0')
--   properties                                NT_GNU_PROPERTY_TYPE_0: CET ('x86_feature_1_and:IBT,
--                                             SHSTK'), the x86-64 ISA level, AArch64 BTI/PAC
--   package_note                              systemd's .note.package JSON, where present
--   comment                                   the .comment strings: compilers and linkers
--   go_version, go_modinfo                    Go's build info (Go 1.18+); Debian builds Go
--                                             without modules, so modinfo is mostly build flags
--   pie, relro, bind_now, stack, textrel,     the hardening checksec reports. `stack` is the
--   stack_protector, fortified                PT_GNU_STACK flags ('RW'; 'RWX' is an executable
--                                             stack; '' means no PT_GNU_STACK at all). `fortified`
--                                             is the __*_chk functions imported.
--   dynamic_symbols, static_symbols           symbol counts in .dynsym and .symtab, null symbol
--                                             not counted; `imports`/`exports` are the undefined
--                                             and defined global ones of .dynsym
--   stripped                                  no .symtab
--   debug_info                                has .debug_info (or the old .zdebug_info)
ATTACH TABLE datasets.debian_binary_elf UUID 'ae02c749-46a6-5c66-a6f2-6a113c978fa6'
(
    sha256 FixedString(32),
    size UInt64,
    truncated Bool,
    class UInt8,
    byte_order LowCardinality(String),
    osabi LowCardinality(String),
    abi_version UInt8,
    type LowCardinality(String),
    machine LowCardinality(String),
    machine_code UInt16,
    flags UInt32,
    entry UInt64,
    segments UInt32,
    sections UInt32,
    interpreter LowCardinality(String),
    soname String,
    needed Array(String),
    rpath String,
    runpath String,
    version_needs Array(Tuple(library String, version String)),
    version_defs Array(String),
    build_id String,
    debuglink String,
    debugaltlink String,
    abi_tag LowCardinality(String),
    properties Array(LowCardinality(String)),
    package_note String,
    comment Array(LowCardinality(String)),
    go_version LowCardinality(String),
    go_modinfo String,
    pie Bool,
    relro LowCardinality(String),
    bind_now Bool,
    stack LowCardinality(String),
    textrel Bool,
    stack_protector Bool,
    fortified Array(LowCardinality(String)),
    dynamic_symbols UInt32,
    static_symbols UInt32,
    imports UInt32,
    exports UInt32,
    stripped Bool,
    debug_info Bool,
    error String
)
ENGINE = MergeTree
ORDER BY sha256
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
