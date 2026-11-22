-- The whole planet as one image, drawn from the summary columns alone.
--
--     clickhouse client --database datasets --queries-file 06_the_world.sql > world.png
--
-- The grid and the canvas are the same shape, which is the happy accident that makes this
-- cheap. There are 360 x 6 = 2,160 squares of longitude and 180 x 6 = 1,080 of latitude, so a
-- 2160 x 1080 canvas is exactly one pixel per row of this table. No sampling, no aggregation,
-- no array is read: the image is `mean_m` of 2.35 million rows, plotted where each belongs.
--
-- It is an equirectangular projection - the one that stretches the poles sideways - because
-- that is what plotting raw degrees gives you.
--
-- The colours are a hypsometric tint, the convention atlases use: blues by depth, then green
-- lowland through brown upland to white above the snow line. The ocean is coloured from real
-- bathymetry rather than filled flat, which is why the mid-ocean ridges and the trenches show.
WITH
    -- Linear interpolation between two colours.
    (a, b, t) -> toUInt8(greatest(0, least(255, a + (b - a) * greatest(0, least(1, t))))) AS mix,
    mean_m AS h
-- The pixel index is integer arithmetic, not (west + 180) * 6. The square's west edge is
-- lon_deg + sub_col/6, and six times that lands on 648.99998 rather than 649 often enough that
-- truncating collapses every other column onto its neighbour - the first version of this drew
-- the world with vertical stripes through it. lon_deg and sub_col are already the integers the
-- canvas wants.
SELECT
    toUInt16((lon_deg + 180) * 6 + sub_col) AS x,
    toUInt16((89 - lat_deg) * 6 + sub_row) AS y,
    if(h < 0, mix(5, 90, (h + 6000) / 6000), if(h < 1500, mix(60, 190, h / 1500), mix(190, 250, (h - 1500) / 3500))) AS r,
    if(h < 0, mix(20, 160, (h + 6000) / 6000), if(h < 1500, mix(120, 160, h / 1500), mix(160, 250, (h - 1500) / 3500))) AS g,
    if(h < 0, mix(70, 215, (h + 6000) / 6000), if(h < 1500, mix(60, 90, h / 1500), mix(90, 250, (h - 1500) / 3500))) AS b
FROM elevation_tiles
SETTINGS output_format_image_width = 2160, output_format_image_height = 1080
FORMAT PNG;
