-- The most appreciated photos inside a map tile, the way adsb.exposed picks the thumbnails it shows.
-- Mercator coordinates are materialized columns and the sort key is their Morton code, so this is a
-- short range scan rather than a scan of the table.
WITH bitShiftLeft(1::UInt64, 32 - 10) AS tile,
     tile * 512 AS x_begin, tile * 513 AS x_end,
     tile * 340 AS y_begin, tile * 341 AS y_end
SELECT url_sq, url_k, title, count_faves, count_views
FROM photos
WHERE mercator_x >= x_begin AND mercator_x < x_end
  AND mercator_y >= y_begin AND mercator_y < y_end
  AND has(sizes, 'k')
ORDER BY count_faves DESC, count_views DESC
LIMIT 15;
