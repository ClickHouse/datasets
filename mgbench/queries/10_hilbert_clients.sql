-- Where the readers came from, as a picture of IPv4.
--     clickhouse client --database datasets --queries-file 10_hilbert_clients.sql > ipv4.png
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
-- Coloured by requests per /24 on a log scale. A web server's clients are nothing like a census:
-- the space is almost entirely dark, and what lights up is residential broadband and the mobile
-- carriers' NAT pools, where one address speaks for thousands of people.
SELECT tupleElement(hilbertDecode(2, block), 1) AS x,
       tupleElement(hilbertDecode(2, block), 2) AS y,
       toUInt8(255 * least(1., v * 2.4)) AS r,
       toUInt8(255 * least(1., greatest(0., v * 2.4 - 0.6))) AS g,
       toUInt8(255 * least(1., greatest(0., v * 2.4 - 1.4))) AS b
FROM
(
    SELECT block, log2(1 + c) / log2(1 + max(c) OVER ()) AS v
    FROM (SELECT bitShiftRight(toUInt32(client_ip), 8) AS block, count() AS c
          FROM mgbench_logs2 GROUP BY block)
)
SETTINGS output_format_image_width = 4096, output_format_image_height = 4096
FORMAT PNG;
