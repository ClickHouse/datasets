-- The planet, counted.
--
-- 65,341 one-degree tiles become 2,352,276 squares of 600x600, which is 846 billion height
-- samples covering every point on Earth exactly once.
SELECT
    count() AS squares,
    uniqExact(tile) AS source_tiles,
    count() * 360000 AS samples,
    round(100 * sum(below_sea_pixels) / sum(360000), 1) AS pct_at_or_below_sea_level,
    round(100 * sum(void_pixels) / sum(360000), 3) AS pct_void,
    sum(anomalous_pixels) AS artifact_pixels,
    min(min_m) AS lowest_m,
    max(max_m) AS highest_m,
    round(min(south)) AS south,
    round(max(north)) AS north
FROM elevation_tiles;
