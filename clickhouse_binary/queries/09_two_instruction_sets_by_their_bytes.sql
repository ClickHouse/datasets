-- The same source code compiled for x86-64 and for AArch64, told apart by nothing but byte frequencies.
--     clickhouse client --database datasets --queries-file 09_two_instruction_sets_by_their_bytes.sql > bytes.png
--
-- Six bands, one per (architecture, kind of section) of the newest release - amd64 above arm64,
-- for the code, the read-only data and the unwind tables - and 256 columns, one per byte value
-- from 0x00 at the left to 0xFF at the right. Brightness is how common that byte is in that part
-- of the binary, on a log scale, each band stretched from its rarest byte value to its most common.
--
-- The code bands are the instruction sets' fingerprints. x86-64's variable-length encoding leaves
-- sharp vertical lines at its favourite opcodes and prefixes - 0x48/0x49/0x4C, the REX.W prefixes
-- of 64-bit operations, 0x89 and 0x8B (mov), 0xE8 (call), 0x0F (two-byte opcodes), 0xFF - over an
-- uneven background. AArch64's fixed 32-bit instructions spread far more evenly, with its own
-- ridges where the register fields and the top bits of the common opcodes land. The read-only
-- data and the unwind tables, being data, look nearly the same on both architectures.
SELECT
    toUInt32(byte) * 4 + dx AS x,
    toUInt32(row) * 64 + dy AS y,
    -- one hue, from the surface (#191919) to pale blue (#cce3fd) through the palette's blue
    toUInt8(if(v < 0.5, 25 + (51 - 25) * v * 2, 51 + (204 - 51) * (v - 0.5) * 2)) AS r,
    toUInt8(if(v < 0.5, 25 + (140 - 25) * v * 2, 140 + (227 - 140) * (v - 0.5) * 2)) AS g,
    toUInt8(if(v < 0.5, 25 + (237 - 25) * v * 2, 237 + (253 - 237) * (v - 0.5) * 2)) AS b
FROM
(
    SELECT
        (toUInt8(arch) - 1) * 3 + k - 1 AS row,
        byte,
        (log(n) - log(min(n) OVER w)) / (log(max(n) OVER w) - log(min(n) OVER w)) AS v
    FROM
    (
        SELECT arch, byte,
            multiIf(startsWith(section, '.text'), 1, startsWith(section, '.rodata'), 2,
                    section IN ('.eh_frame', '.eh_frame_hdr', '.gcc_except_table'), 3, 0) AS k,
            count() AS n
        FROM clickhouse_binary_bytes
        WHERE (version_major, version_minor, version_patch, version_addendum) = (
            SELECT version_major, version_minor, version_patch, version_addendum
            FROM clickhouse_binary_versions
            GROUP BY ALL HAVING count() = 2
            ORDER BY version_major DESC, version_minor DESC, version_patch DESC, version_addendum DESC LIMIT 1)
        GROUP BY arch, byte, k
        HAVING k > 0
    )
    WINDOW w AS (PARTITION BY arch, k)
)
ARRAY JOIN range(4) AS dx
ARRAY JOIN range(62) AS dy
SETTINGS output_format_image_width = 1024, output_format_image_height = 384
FORMAT PNG;
