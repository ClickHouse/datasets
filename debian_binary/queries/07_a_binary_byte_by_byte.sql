-- /usr/bin/ls, one pixel per byte, in file order. Read it top to bottom, 512 bytes to a row.
--     clickhouse client --database datasets --queries-file 07_a_binary_byte_by_byte.sql > ls.png
--
-- Coloured by what kind of byte it is, the scheme binvis.io made familiar: black for 0x00, white
-- for 0xFF, blue for printable ASCII, green for the other ASCII control characters, red for
-- everything at or above 0x80. With nothing more than that, the anatomy of an ELF executable
-- shows: the header and program headers at the top, a long band of machine code (`.text` -
-- red and blue speckle, because x86 opcodes are spread across the whole byte range), then the
-- read-only data where the strings are (solid blue: help text, error messages, format strings),
-- the zero-padded alignment gaps between sections (black), and the symbol and relocation tables
-- at the end, whose fixed-width records come out as vertical stripes.
--
-- `reinterpret(content, 'Array(UInt8)')` turns the String into its bytes in one step; the blob
-- is selected alone in the inner query so that ARRAY JOIN replicates nothing else.
SELECT
    (i - 1) % 512 AS x,
    intDiv(i - 1, 512) AS y,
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
SETTINGS output_format_image_width = 512, output_format_image_height = 350
FORMAT PNG;
