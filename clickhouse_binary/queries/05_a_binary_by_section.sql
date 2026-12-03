-- The newest ClickHouse binary as one picture, coloured by what each part of the file is.
--     clickhouse client --database datasets --queries-file 05_a_binary_by_section.sql > sections.png
--
-- Read it like a page, left to right and top to bottom: 1024 x 1024 pixels, each standing for
-- about 700 bytes and painted with the kind of section most of them belong to. The ELF header is
-- the first pixel; then the read-only data (orange), which in a modern build comes before the
-- code; the unwind tables that let a C++ exception or a stack trace walk back through every
-- frame (aqua) - a surprising share of the file; the machine code itself (blue), about half;
-- then writable data (magenta) and, last, the symbol table (violet).
--
-- It reads the binary's 700 million rows, but only the `offset` and `section` columns, which
-- compress to almost nothing.
--
-- The colours, by kind of section (index 1 is padding, which stays the background): code blue,
-- read-only data orange, unwind tables aqua, dynamic-linking tables yellow, writable data
-- magenta, debug info green, symbol tables violet, headers and everything else red.
WITH [25, 51, 231, 0, 210, 226, 10, 152, 235] AS R,
     [25, 140, 102, 168, 142, 77, 172, 135, 98] AS G,
     [25, 237, 36, 136, 5, 139, 35, 239, 99] AS B,
     (SELECT (version_major, version_minor, version_patch, version_addendum, arch, intDiv(file_size, 1048576) + 1)
      FROM clickhouse_binary_versions WHERE arch = 'amd64'
      ORDER BY version_major DESC, version_minor DESC, version_patch DESC, version_addendum DESC
      LIMIT 1) AS pick
SELECT
    px % 1024 AS x,
    intDiv(px, 1024) AS y,
    R[k + 1] AS r, G[k + 1] AS g, B[k + 1] AS b
FROM
(
    SELECT
        intDiv(offset, pick.6) AS px,
        anyHeavy(multiIf(
            section = '', 0,
            startsWith(section, '.text') OR section IN ('.init', '.fini', '.plt', '.plt.got', '.plt.sec', '.iplt',
                'malloc_hook', 'google_malloc', '__libc_freeres_fn', '__rseq_failure'), 1,
            startsWith(section, '.rodata') OR section IN ('protodesc_cold', 'flags_help_cold', '.interp'), 2,
            section IN ('.eh_frame', '.eh_frame_hdr', '.gcc_except_table'), 3,
            startsWith(section, '.rel') OR startsWith(section, '.dyn') OR startsWith(section, '.gnu.hash')
                OR startsWith(section, '.gnu.version') OR section = '.hash', 4,
            startsWith(section, '.data') OR startsWith(section, '.tdata') OR startsWith(section, '.got')
                OR endsWith(section, '_array') OR section = '.jcr', 5,
            startsWith(section, '.debug') OR startsWith(section, '.zdebug'), 6,
            section IN ('.symtab', '.strtab', '.shstrtab', '.clickhouse.symbols', '.gnu_debugdata'), 7,
            8)) AS k
    FROM clickhouse_binary_bytes
    WHERE (version_major, version_minor, version_patch, version_addendum, arch)
        = (pick.1, pick.2, pick.3, pick.4, pick.5)
    GROUP BY px
)
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
