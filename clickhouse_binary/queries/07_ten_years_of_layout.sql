-- Ten years of the ClickHouse binary, one band per minor release, drawn to scale.
--     clickhouse client --database datasets --queries-file 07_ten_years_of_layout.sql > strata.png
--
-- Each horizontal band is the last patch release of one minor version, amd64, oldest at the top;
-- its length is the file's size against the largest binary, and its colours are the sections in
-- file order (the same colours as queries 05 and 06). Read down the picture to see the build
-- change:
--  - until 22.x the file opens with dynamic-linking tables (yellow) a fifth of its size: the
--    binary was linked with -rdynamic, which exported several hundred thousand symbols into
--    .dynsym so that stack traces could name functions;
--  - read-only data (orange) and the unwind tables (aqua) move from after the code to before it
--    at 20.x, with the switch of linker;
--  - in 23.x the exports go and a full static symbol table (violet) takes their place, at the end
--    and a quarter of the file;
--  - in 26.x that table collapses into the compact .clickhouse.symbols, the thin violet strip, and
--    XRay's instrumentation map (red) appears beside the unwind tables.
-- Where a band has no colour the file has ended; black is what PNG leaves unpainted.
--
-- It reads only the section tables in clickhouse_binary_versions, so it is instant.
WITH [25, 51, 231, 0, 210, 226, 10, 152, 235] AS R,
     [25, 140, 102, 168, 142, 77, 172, 135, 98] AS G,
     [25, 237, 36, 136, 5, 139, 35, 239, 99] AS B,
     1600 AS width, 1024 AS height,
     releases AS (
        SELECT row_number() OVER (ORDER BY version_major, version_minor) - 1 AS i,
               count() OVER () AS n, max(file_size) OVER () AS longest,
               sections.name AS names, sections.offset AS offsets, sections.size AS sizes, sections.type AS types
        FROM clickhouse_binary_versions
        WHERE arch = 'amd64'
          AND (version_major, version_minor, version_patch, version_addendum) IN (
              SELECT version_major, version_minor, max((version_patch, version_addendum)).1, max((version_patch, version_addendum)).2
              FROM clickhouse_binary_versions WHERE arch = 'amd64' GROUP BY version_major, version_minor))
SELECT x, y, R[k + 1] AS r, G[k + 1] AS g, B[k + 1] AS b
FROM
(
    SELECT
        i, n, section, k,
        arrayJoin(range(toUInt32(intDiv(offset * width, longest)),
                        toUInt32(greatest(intDiv((offset + size) * width, longest), intDiv(offset * width, longest) + 1)))) AS x
    FROM
    (
        SELECT i, n, longest, s.1 AS section, s.2 AS offset, s.3 AS size,
            multiIf(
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
                8) AS k
        FROM releases
        -- NOBITS sections (.bss, .tbss) take no room in the file
        ARRAY JOIN arrayFilter(t -> t.4 != 'NOBITS' AND t.3 > 0, arrayZip(names, offsets, sizes, types)) AS s
    )
)
ARRAY JOIN range(toUInt32(intDiv(i * height, n)), toUInt32(greatest(intDiv((i + 1) * height, n) - 1, intDiv(i * height, n) + 1))) AS y
SETTINGS output_format_image_width = 1600, output_format_image_height = 1024
FORMAT PNG;
