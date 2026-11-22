-- Where the world's A records point, as a picture of IPv4.
--     clickhouse client --database datasets --queries-file 09_hilbert_a_records.sql > ipv4.png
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
-- ONE DAY, not the whole archive: every day re-resolves the same names, so a single measurement
-- day already covers the address space, and the other 260 billion rows would only redraw it.
--
-- Coloured by how many names resolve into each /24, on a log scale - unlike a census, this is
-- not a fraction of anything: one address can be the A record of a million names, and shared
-- hosting means it usually is. The brightest blocks are the large CDNs.
WITH (SELECT max(date) FROM openintel_fdns) AS day
SELECT tupleElement(hilbertDecode(2, block), 1) AS x,
       tupleElement(hilbertDecode(2, block), 2) AS y,
       toUInt8(255 * least(1., v * 2.4)) AS r,
       toUInt8(255 * least(1., greatest(0., v * 2.4 - 0.6))) AS g,
       toUInt8(255 * least(1., greatest(0., v * 2.4 - 1.4))) AS b
FROM
(
    -- `max(c) OVER ()` rather than a second aggregate over the same rows: the grid is small, and
    -- the alternative reads the day's measurements twice.
    SELECT block, log2(1 + c) / log2(1 + max(c) OVER ()) AS v
    FROM
    (
        SELECT bitShiftRight(toUInt32(toIPv4OrDefault(ip4_address)), 8) AS block, count() AS c
        FROM openintel_fdns
        WHERE date = day AND ip4_address != ''
        GROUP BY block
    )
)
SETTINGS output_format_image_width = 4096, output_format_image_height = 4096
FORMAT PNG;
