-- A map tile of access points. mercator_x and mercator_y are materialized from the coordinates with
-- minmax indices, so a bounding box is a range scan rather than a full read.
WITH bitShiftLeft(1::UInt64, 32 - 10) AS tile   -- zoom 10
SELECT
    intDiv(mercator_x, tile) AS x,
    intDiv(mercator_y, tile) AS y,
    count() AS access_points
FROM mylnikov_wifi
WHERE mercator_x BETWEEN 0x7F000000 AND 0x80000000   -- a slice through Greenwich
GROUP BY x, y
ORDER BY access_points DESC
LIMIT 25;
