-- A density tile over San Francisco, using the materialized Mercator columns.
WITH bitShiftLeft(1::UInt64, 32 - 12) AS tile_size,
     toUInt64(0xFFFFFFFF * ((-122.45 + 180) / 360)) AS centre_x,
     toUInt64(0xFFFFFFFF * (0.5 - log(tan((37.77 + 90) / 360 * pi())) / 2 / pi())) AS centre_y
SELECT
    intDiv(mercator_x - (centre_x - tile_size), tile_size * 2 / 32) AS x,
    intDiv(mercator_y - (centre_y - tile_size), tile_size * 2 / 32) AS y,
    count() AS incidents
FROM sfpd_incidents
WHERE lat != 0
  AND mercator_x BETWEEN centre_x - tile_size AND centre_x + tile_size
  AND mercator_y BETWEEN centre_y - tile_size AND centre_y + tile_size
GROUP BY x, y
ORDER BY incidents DESC
LIMIT 20;
