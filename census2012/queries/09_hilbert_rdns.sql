-- The reverse DNS of the whole internet, as a picture: which parts of IPv4 have PTR records.
--     clickhouse client --database datasets --queries-file 09_hilbert_rdns.sql > ipv4.png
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
-- Coloured by what fraction of each /24 answers, not by how many rows fell in it: every address
-- was looked up exactly once, so a count would draw the census's own coverage rather than the
-- internet's. Black is a /24 with no PTR at all, red a tenth of it, yellow two thirds, white a
-- block where every address resolves - the signature of a hosting provider that names each one.
SELECT tupleElement(hilbertDecode(2, block), 1) AS x,
       tupleElement(hilbertDecode(2, block), 2) AS y,
       toUInt8(255 * least(1., f * 3)) AS r,
       toUInt8(255 * least(1., greatest(0., f * 3 - 1))) AS g,
       toUInt8(255 * least(1., greatest(0., f * 3 - 2))) AS b
FROM
(
    SELECT bitShiftRight(toUInt32(ip), 8) AS block, countIf(name != '') / 256. AS f
    FROM census2012_rdns
    GROUP BY block
)
SETTINGS output_format_image_width = 4096, output_format_image_height = 4096
FORMAT PNG;
