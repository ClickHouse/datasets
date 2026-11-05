-- Where the land meets the sea, by arithmetic rather than by geometry.
--
-- A square that is part land and part water has below_sea_pixels somewhere between 0 and
-- 360,000, which makes the coastline findable without any geometry at all. The answer for the
-- planet: about 65% of squares are entirely below sea level, 32% entirely above, and under 4%
-- are coast.
--
-- There are no voids in this composite - not one pixel of -32768 in 839.8 billion. SRTM alone is
-- full of them, mostly where its radar failed on steep terrain, but Tilezen fills every gap from
-- another model. `void_pixels` is kept because the .hgt format allows the value and a future
-- release could reintroduce it; today it is 0 everywhere, and that is itself worth knowing
-- before anyone writes a void-handling branch they do not need.
--
-- The artifacts, though, are where you would guess: 180,537 of the 181,409 anomalous pixels are
-- in coastal squares. That is the seam. A coastal square is where a terrestrial model has to be
-- stitched to ETOPO1 bathymetry, and the places this composite disagrees with itself are the
-- places two models meet.
SELECT
    multiIf(below_sea_pixels = 0, 'all land',
            below_sea_pixels = 360000, 'all water',
            'coast') AS kind,
    count() AS squares,
    round(100 * count() / (SELECT count() FROM elevation_tiles), 1) AS pct,
    sum(void_pixels) AS void_pixels,
    sum(anomalous_pixels) AS artifact_pixels,
    round(avg(mean_m)) AS avg_height_m
FROM elevation_tiles
GROUP BY kind
ORDER BY squares DESC;
