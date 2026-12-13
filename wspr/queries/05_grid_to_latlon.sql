-- Maidenhead locator to latitude and longitude, because the table stores the locator and not the
-- coordinates. Four more Float32 columns on twelve billion rows would buy nothing this does not.
--
-- A locator is two letters (a 20 deg by 10 deg field), two digits (a 2 deg by 1 deg square) and
-- optionally two more letters (a subsquare, 5 by 2.5 minutes). This returns the *centre* of
-- whatever precision was given, so a four-character locator is accurate to about 50 km and a
-- six-character one to about 3 km. It is a location to within a square, not a position.
--
-- Checked against known squares: JO40kd -> 50.1458 N 8.8750 E (Frankfurt), FN20qi -> 40.3542 N
-- 74.6250 W (Princeton, where WSPR was written), IO91vi -> 51.3542 N 0.2083 W (London), and the
-- two corners AA00aa -> 89.9792 S 179.9583 W and RR99xx -> 89.9792 N 179.9583 E.
WITH
    -- Reusable: substitute tx_grid or rx_grid for `grid`.
    (position('ABCDEFGHIJKLMNOPQR', upper(substring(grid, 1, 1))) - 1) * 20
      + toUInt8(substring(grid, 3, 1)) * 2
      + if(length(grid) >= 6, (position('abcdefghijklmnopqrstuvwx', lower(substring(grid, 5, 1))) - 1) / 12. + 1 / 24., 1.)
      - 180 AS grid_lon,
    (position('ABCDEFGHIJKLMNOPQR', upper(substring(grid, 2, 1))) - 1) * 10
      + toUInt8(substring(grid, 4, 1))
      + if(length(grid) >= 6, (position('abcdefghijklmnopqrstuvwx', lower(substring(grid, 6, 1))) - 1) / 24. + 1 / 48., 0.5)
      - 90 AS grid_lat
SELECT grid, round(grid_lat, 4) AS lat, round(grid_lon, 4) AS lon
FROM (
    SELECT tx_grid AS grid, count() AS spots
    FROM wspr_spots
    WHERE band = 14 AND time >= '2026-04-01'
    GROUP BY grid
    ORDER BY spots DESC
    LIMIT 1000
);
