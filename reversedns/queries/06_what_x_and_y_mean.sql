-- The Morton curve, demonstrated rather than described.
--
-- `x` and `y` are the 32 bits of the address dealt alternately into two 16-bit coordinates, so a
-- prefix is always a square. Fixing the top 16 bits of an address fixes the top 8 bits of both
-- coordinates, which means every address of a /16 lands in one 256x256 block whose corner is at a
-- multiple of 256 - and that is what the first two columns show: the block index is the same for
-- the lowest and the highest address of the network, so the whole network is inside it.
--
-- The bounding box of the rows is reported next to it and is usually smaller, because it covers
-- the addresses that actually answered rather than the 65,536 in the network. That is a fact
-- about the scan, not about the curve; `in_one_block` is the part that is a property of the
-- layout and holds whatever the data looks like.
--
-- That is the whole reason the map works. Laid out row-major instead - x the low 16 bits, y the
-- high ones - a /16 would be a single scanline and a /24 an invisible dash, and the picture would
-- be horizontal streaks rather than the nested squares of the real allocation structure.
WITH toIPv4(net) AS first_ip,
     toIPv4(toUInt32(first_ip) + 65535) AS last_ip,
     mortonDecode(2, toUInt32(first_ip)) AS lo,
     mortonDecode(2, toUInt32(last_ip)) AS hi
SELECT net AS network,
       (lo.1 DIV 256, lo.2 DIV 256) AS block,
       lo.1 DIV 256 = hi.1 DIV 256 AND lo.2 DIV 256 = hi.2 DIV 256 AS in_one_block,
       (lo.1, lo.2) AS block_corner,
       (SELECT count() FROM reversedns WHERE ip BETWEEN first_ip AND last_ip) AS answered,
       (SELECT (min(x), max(x), min(y), max(y)) FROM reversedns
         WHERE ip BETWEEN first_ip AND last_ip) AS bounding_box_of_answers
FROM values('net String', '1.1.0.0', '8.8.0.0', '13.107.0.0', '192.168.0.0');
