-- How random every part of a binary is: busybox, coloured by Shannon entropy, on a Hilbert curve.
--     clickhouse client --database datasets --queries-file 09_entropy_on_a_hilbert_curve.sql > busybox-entropy.png
--
-- Entropy is the reverse engineer's first look at an unknown file. Zero padding and repeated
-- tables are near zero (black); text sits low (blue); machine code is in the middle (magenta);
-- and compressed or encrypted data is as close to random as a byte stream gets (pale yellow) -
-- which is how a packed executable, an embedded archive or an encrypted firmware blob gives
-- itself away. busybox has one such patch, the solid yellow near the end: from offset 777,649 it
-- carries every applet's `--help` text as a bzip2 stream with its leading `BZ` cut off (`h1`,
-- then the block magic 0x314159265359), unpacked on demand to keep the binary small.
-- Swap the path for any file; `ipxe.lkrn` or an `.se` firmware image is almost
-- uniformly bright, `ls` almost all mid-range.
--
-- One aggregate does the measuring: ClickHouse's `entropy()` over the bytes of each 64-byte
-- block. Sixty-four samples can show at most six bits of entropy, so it is divided by 6 rather
-- than 8, or nothing would ever look random. Each block is then painted over its 64 positions
-- on the curve. busybox is 846,600 bytes; 1024 x 1024 holds 1,048,576.
SELECT
    tupleElement(hilbertDecode(2, toUInt32(blk * 64 + k)), 1) AS x,
    tupleElement(hilbertDecode(2, toUInt32(blk * 64 + k)), 2) AS y,
    toUInt8(255 * least(1, greatest(0, (e - 0.35) / 0.45))) AS r,
    toUInt8(255 * least(1, greatest(0, (e - 0.8) / 0.2))) AS g,
    toUInt8(255 * least(1, e / 0.35) * (1 - 0.7 * least(1, greatest(0, (e - 0.75) / 0.25)))) AS b
FROM
(
    SELECT intDiv(i - 1, 64) AS blk, entropy(byte) / 6 AS e, count() AS n
    FROM
    (
        SELECT reinterpret(content, 'Array(UInt8)') AS bytes
        FROM debian_binary_files
        WHERE package = 'busybox' AND member = 'data' AND path = '/usr/bin/busybox'
        LIMIT 1
    )
    ARRAY JOIN bytes AS byte, arrayEnumerate(bytes) AS i
    GROUP BY blk
)
ARRAY JOIN range(64) AS k
WHERE k < n
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
