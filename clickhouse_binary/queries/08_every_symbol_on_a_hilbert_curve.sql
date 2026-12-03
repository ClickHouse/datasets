-- Every function and object of the newest ClickHouse binary as a patch of its own, on a Hilbert curve.
--     clickhouse client --database datasets --queries-file 08_every_symbol_on_a_hilbert_curve.sql > symbols.png
--
-- Each pixel is about 700 bytes and takes the symbol most of them belong to; the colour is picked
-- from the symbol's name by a hash - one of the eight palette hues, at one of four brightnesses -
-- so that neighbours differ and each symbol reads as one patch. What is left dark belongs to no
-- symbol: headers, padding, unwind tables, and code the symbol table does not name.
--
-- The size distribution is the picture. The code is a fine sand of hundreds of thousands of
-- small functions - most of a pixel each or less - with a few templated monsters standing out,
-- while the read-only data is a handful of big blocks: the 31 MiB ICU data file, the compressed
-- dictionaries and web UI assets ClickHouse serves from inside itself, the time-zone database.
WITH [51, 231, 0, 210, 226, 10, 152, 235] AS R,
     [140, 102, 168, 142, 77, 172, 135, 98] AS G,
     [237, 36, 136, 5, 139, 35, 239, 99] AS B,
     (SELECT (version_major, version_minor, version_patch, version_addendum, arch, intDiv(file_size, 1048576) + 1)
      FROM clickhouse_binary_versions WHERE arch = 'amd64'
      ORDER BY version_major DESC, version_minor DESC, version_patch DESC, version_addendum DESC
      LIMIT 1) AS pick
SELECT
    tupleElement(hilbertDecode(2, toUInt32(px)), 1) AS x,
    tupleElement(hilbertDecode(2, toUInt32(px)), 2) AS y,
    toUInt8(if(s = '', 25, 25 + (R[h % 8 + 1] - 25) * l)) AS r,
    toUInt8(if(s = '', 25, 25 + (G[h % 8 + 1] - 25) * l)) AS g,
    toUInt8(if(s = '', 25, 25 + (B[h % 8 + 1] - 25) * l)) AS b
FROM
(
    SELECT
        intDiv(offset, pick.6) AS px,
        anyHeavy(symbol) AS s,
        cityHash64(s) AS h,
        0.55 + 0.15 * (intDiv(h, 8) % 4) AS l
    FROM clickhouse_binary_bytes
    WHERE (version_major, version_minor, version_patch, version_addendum, arch)
        = (pick.1, pick.2, pick.3, pick.4, pick.5)
    GROUP BY px
)
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
