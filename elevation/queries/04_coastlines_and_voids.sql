-- Where the model does not know, and where the land meets the sea.
--
-- A square that is part land and part water has below_sea_pixels somewhere between 0 and
-- 360,000, which makes the coastline findable by arithmetic rather than by geometry.
--
-- Voids are where no source covered a pixel. They cluster: steep terrain defeated SRTM's radar,
-- and the composite's seams show up as thin lines of them.
SELECT
    multiIf(below_sea_pixels = 0, 'all land',
            below_sea_pixels = 360000, 'all water',
            'coast') AS kind,
    count() AS squares,
    round(100 * count() / (SELECT count() FROM elevation_tiles), 1) AS pct,
    round(avg(void_pixels), 1) AS avg_void_pixels,
    round(avg(mean_m)) AS avg_height_m
FROM elevation_tiles
GROUP BY kind
ORDER BY squares DESC;
