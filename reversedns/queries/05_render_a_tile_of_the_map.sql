-- One tile of the map at reversedns.space, rendered by the database.
--
-- This is the query behind the site (see prepare.sh in ClickHouse/reversedns.space), with the
-- zoom and tile indices fixed. Each address is a point on a 65536x65536 square via the Morton
-- curve; the colour of a pixel is the average of the colours of the addresses that fall in it,
-- and an address is coloured by hashing its registrable domain into RGB - so a block belonging
-- to one organisation comes out a single flat colour, and the map reads as a map.
--
-- `FORMAT PNG` writes the image directly. Piping the result to a file gives a viewable tile:
--   clickhouse client --database datasets --query "$(cat 05_render_a_tile_of_the_map.sql)" > tile.png
WITH 1024 AS w, 1024 AS h,
     0 AS zoom, 0 AS tile_x, 0 AS tile_y,
     bitShiftRight(65536, zoom) AS crop,
     tile_x * crop AS left, tile_y * crop AS top,
     cutToFirstSignificantSubdomain(domain) AS org,
     sipHash64(org) AS hash,
     mortonDecode(2, toUInt32(ip)) AS p
SELECT avg(hash MOD 256)::UInt8 AS r,
       avg(hash DIV 256 MOD 256)::UInt8 AS g,
       avg(hash DIV 65536 MOD 256)::UInt8 AS b
FROM reversedns
WHERE status = 0 AND domain != ''
  AND p.1 >= left AND p.1 < left + crop
  AND p.2 >= top  AND p.2 < top + crop
GROUP BY (p.1 - left) DIV (crop DIV w) AS x,
         (p.2 - top)  DIV (crop DIV h) AS y
ORDER BY y * w + x WITH FILL FROM 0 TO w * h
FORMAT PNG;
