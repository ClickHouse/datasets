-- Eight instruction sets told apart by nothing but byte frequencies: 512 ELF programs, one per row.
--     clickhouse client --database datasets --queries-file 14_instruction_sets_by_their_bytes.sql > isa-bytes.png
--
-- Each row of the image is one file's histogram of byte values - 0x00 at the left, 0xFF at the
-- right, four pixels per value, brightness the log of how often that byte occurs relative to
-- the file's commonest. 64 executables or shared libraries are drawn at random from each of
-- eight machines, two pixels a row, in bands of 128 pixels from the top:
--
--   x86-64, i386, AArch64, 32-bit ARM, RISC-V, MIPS, PowerPC 64 (both byte orders), AMD GPU
--
-- An amd64 archive still holds a few thousand foreign programs: the cross-toolchain libcs,
-- firmware for Qualcomm boards, valgrind's helpers, ROCm's GPU code objects. The band edges are
-- where the texture of the rows changes, and that is the idea behind statistical ISA
-- identification (Clemens 2015; the cpu_rec tool): an encoding leaves its fingerprint in the
-- byte distribution, so a column that is hot in one band is cold in the next. The AMD GPU band
-- at the bottom is the one nobody could miss.
--
-- Only ELF types 2 and 3 (executables and shared objects) are sampled. Without that the minor
-- architectures are mostly grub's debug modules and Go's .gox export data - DWARF and text in
-- an ELF wrapper - and every band looks the same.
--
-- The machine is read from the 64-byte `head`, byte-swapped for big-endian files, and the
-- sample is chosen from `head` and `sha256` alone, so `content` is only read for the 512 files
-- drawn - through the primary key, by an IN on (package, version, architecture, member, path).
-- Choosing them still reads `head` for all 12 million files, about a minute and a half cold.
WITH [62, 3, 183, 40, 243, 8, 21, 224] AS machines
SELECT
    byte * 4 + dx AS x,
    (grp * 64 + rn) * 2 + dy AS y,
    toUInt8(255 * least(1., v * 1.5)) AS r,
    toUInt8(255 * least(1., greatest(0., v * 1.5 - 0.5))) AS g,
    toUInt8(255 * least(1., greatest(0., v * 1.5 - 1.0))) AS b
FROM
(
    SELECT grp, rn, byte, log(1 + c) / log(1 + max(c) OVER (PARTITION BY grp, rn)) AS v
    FROM
    (
        SELECT grp, rn, byte, count() AS c
        FROM
        (
            SELECT grp, row_number() OVER (PARTITION BY grp ORDER BY cityHash64(sha256)) - 1 AS rn, bytes
            FROM
            (
                SELECT
                    indexOf(machines, if(reinterpretAsUInt8(substring(head, 6, 1)) = 2,
                                         byteSwap(reinterpretAsUInt16(substring(head, 19, 2))),
                                         reinterpretAsUInt16(substring(head, 19, 2)))) - 1 AS grp,
                    sha256,
                    reinterpret(content, 'Array(UInt8)') AS bytes
                FROM debian_binary_files
                WHERE (package, version, architecture, member, path) IN
                (
                    SELECT package, version, architecture, member, path
                    FROM
                    (
                        SELECT package, version, architecture, member, path, sha256,
                               indexOf(machines, if(reinterpretAsUInt8(substring(head, 6, 1)) = 2,
                                                    byteSwap(reinterpretAsUInt16(substring(head, 19, 2))),
                                                    reinterpretAsUInt16(substring(head, 19, 2)))) - 1 AS g
                        FROM debian_binary_files
                        WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF')
                          AND reinterpretAsUInt8(substring(head, 17, 1)) + reinterpretAsUInt8(substring(head, 18, 1)) IN (2, 3)
                          AND size BETWEEN 20000 AND 4000000
                    )
                    WHERE g >= 0
                    ORDER BY g, cityHash64(sha256)
                    LIMIT 64 BY g
                )
            )
        )
        ARRAY JOIN bytes AS byte
        GROUP BY grp, rn, byte
    )
)
ARRAY JOIN [0, 1, 2, 3, 0, 1, 2, 3] AS dx, [0, 0, 0, 0, 1, 1, 1, 1] AS dy
WHERE rn < 64
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
