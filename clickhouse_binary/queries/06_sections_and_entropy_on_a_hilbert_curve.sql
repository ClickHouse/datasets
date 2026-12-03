-- The newest ClickHouse binary on a Hilbert curve: the hue says which section, the brightness how
-- random the bytes are.
--     clickhouse client --database datasets --queries-file 06_sections_and_entropy_on_a_hilbert_curve.sql > hilbert.png
--
-- A Hilbert curve folds the file into a square while keeping neighbours near each other, so a
-- section - a contiguous range of the file - fills one connected region instead of a band of
-- rows, and the sizes compare at a glance. Each of the 1024 x 1024 pixels is about 700
-- consecutive bytes; its colour is the section most of them are in (as in query 05) and its
-- brightness their Shannon entropy. That second channel shows what a section holds: the
-- read-only data is mostly dim text and tables, with a few bright patches that are compressed
-- blobs ClickHouse carries inside itself - the ICU data, the time-zone database, the dictionaries
-- of its text functions; the machine code sits at an even middle; padding goes black.
-- `hilbertDecode(2, n)` turns a position on the curve into (x, y).
WITH [25, 51, 231, 0, 210, 226, 10, 152, 235] AS R,
     [25, 140, 102, 168, 142, 77, 172, 135, 98] AS G,
     [25, 237, 36, 136, 5, 139, 35, 239, 99] AS B,
     (SELECT (version_major, version_minor, version_patch, version_addendum, arch, intDiv(file_size, 1048576) + 1)
      FROM clickhouse_binary_versions WHERE arch = 'amd64'
      ORDER BY version_major DESC, version_minor DESC, version_patch DESC, version_addendum DESC
      LIMIT 1) AS pick
SELECT
    tupleElement(hilbertDecode(2, toUInt32(px)), 1) AS x,
    tupleElement(hilbertDecode(2, toUInt32(px)), 2) AS y,
    -- blend from the background towards the section's colour as the entropy rises; a pixel of
    -- random bytes gets the full colour, one of zeros the background
    toUInt8(25 + (R[k + 1] - 25) * l) AS r,
    toUInt8(25 + (G[k + 1] - 25) * l) AS g,
    toUInt8(25 + (B[k + 1] - 25) * l) AS b
FROM
(
    SELECT
        intDiv(offset, pick.6) AS px,
        -- up to log2(700) = 9.5 bits fit in a pixel, but a byte stream carries at most 8
        least(1, 0.15 + entropy(byte) / 8) AS l,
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
