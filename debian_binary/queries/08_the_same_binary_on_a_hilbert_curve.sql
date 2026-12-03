-- The same /usr/bin/ls laid along a Hilbert curve instead of in rows. Same bytes, same colours.
--     clickhouse client --database datasets --queries-file 08_the_same_binary_on_a_hilbert_curve.sql > ls-hilbert.png
--
-- A byte map in reading order cuts every region of the file into horizontal strips, so a
-- section's shape depends on where its rows happen to wrap. A Hilbert curve fills the square
-- while keeping neighbouring offsets in neighbouring pixels, so a contiguous section of the file
-- becomes a compact blob: `.text`, `.rodata` and the tables each read as one patch, and their
-- relative sizes as areas. It is the arrangement binvis.io and Aldo Cortesi's scurve use, and
-- the one openintel's IPv4 map uses for the same reason.
--
-- 512 x 512 is 262,144 pixels; ls is 179,080 bytes, so the curve stops two thirds of the way
-- round and the rest of the square stays black. `hilbertDecode(2, n)` is the whole geometry.
SELECT
    tupleElement(hilbertDecode(2, toUInt32(i - 1)), 1) AS x,
    tupleElement(hilbertDecode(2, toUInt32(i - 1)), 2) AS y,
    multiIf(byte = 0, 0, byte = 255, 255, byte >= 32 AND byte < 127, 55, byte < 128, 77, 228) AS r,
    multiIf(byte = 0, 0, byte = 255, 255, byte >= 32 AND byte < 127, 126, byte < 128, 175, 26) AS g,
    multiIf(byte = 0, 0, byte = 255, 255, byte >= 32 AND byte < 127, 184, byte < 128, 74, 28) AS b
FROM
(
    SELECT reinterpret(content, 'Array(UInt8)') AS bytes
    FROM debian_binary_files
    WHERE package = 'coreutils' AND member = 'data' AND path = '/usr/bin/ls'
    LIMIT 1
)
ARRAY JOIN bytes AS byte, arrayEnumerate(bytes) AS i
SETTINGS output_format_image_width = 512, output_format_image_height = 512
FORMAT PNG;
