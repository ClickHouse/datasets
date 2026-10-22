-- The hypsometric curve of the Earth: how much of the surface sits at each height.
--
-- Textbooks draw this from a handful of binned numbers. Here it comes out of 846 billion
-- individual samples - though `mean_m` per square is enough for the shape, which is the point of
-- carrying the statistics.
--
-- The two humps are the real result: continental crust around 0-1,000 m and oceanic crust around
-- -4,000 to -5,000 m, with little in between. That bimodality is why plate tectonics took as
-- long as it did to be believed - the sea floor is not a drowned continent.
SELECT
    intDiv(toInt32(mean_m), 500) * 500 AS height_band_m,
    count() AS squares,
    bar(count(), 0, max(count()) OVER (), 60) AS distribution
FROM elevation_tiles
WHERE void_pixels < 180000
GROUP BY height_band_m
ORDER BY height_band_m;
