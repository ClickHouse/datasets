-- Which of the internet answered a ping in 2012, as a picture.
--     clickhouse client --database datasets --queries-file 10_hilbert_ping.sql > ipv4.png
--
-- The whole IPv4 space as one 4096x4096 image, in the arrangement reversedns.space uses. Each
-- pixel is a /24 - 4096 x 4096 is 2^24 pixels and IPv4 is 2^32 addresses - and the pixels are
-- laid out along a HILBERT CURVE rather than in reading order.
--
-- The curve is what makes the picture legible: it is space-filling and locality-preserving, so
-- any CIDR block whose prefix is an even number of bits lands on a perfect square, and the
-- neighbours of an address are its numeric neighbours. Allocations show up as rectangles, and a
-- /8 handed to one organisation is a 256 x 256 tile you can point at. In reading order the same
-- block would be 65,536 disconnected scanlines.
--
-- `hilbertDecode` is the whole of the geometry; the address shifted right by 8 bits IS the
-- pixel's index along the curve.
--
-- The fraction of each /24 that replied 'alive'. This is the measurement the Internet Census was
-- made for, and the one its own famous image showed: the lit areas are the addresses that were
-- up and willing to answer, the dark ones unallocated, firewalled, or simply switched off.
SELECT tupleElement(hilbertDecode(2, block), 1) AS x,
       tupleElement(hilbertDecode(2, block), 2) AS y,
       toUInt8(255 * least(1., f * 3)) AS r,
       toUInt8(255 * least(1., greatest(0., f * 3 - 1))) AS g,
       toUInt8(255 * least(1., greatest(0., f * 3 - 2))) AS b
FROM
(
    SELECT bitShiftRight(toUInt32(ip), 8) AS block,
           countIf(kind = 'alive') / 256. AS f
    FROM census2012_icmp_ping
    GROUP BY block
)
SETTINGS output_format_image_width = 4096, output_format_image_height = 4096
FORMAT PNG;
