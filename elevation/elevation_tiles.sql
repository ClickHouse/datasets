-- The height of every point on Earth, 2.33 million tiles of it, as arrays of metres.
--
-- A complete bare-earth elevation model of the planet at one arc-second - about 30 m at the
-- equator - pole to pole and including the sea floor. Each row is a 600 x 600 pixel square of
-- ground, a tenth of a degree on a side, with its 360,000 heights in `elevation` as plain
-- signed metres. No decoder, no projection library, no tiles to stitch: the numbers are in the
-- row.
--
--     -- The deepest and highest points in the table, and where they are.
--     SELECT tile, round(lat, 3) AS lat, round(lon, 3) AS lon, min_m, max_m
--     FROM datasets.elevation_tiles ORDER BY max_m DESC LIMIT 1
--
-- This is not SRTM, though it contains it. The source is the Mapzen/Tilezen Terrain Tiles
-- service, which composites fourteen elevation models into one seamless surface: SRTM for the
-- land between roughly 60 N and 56 S, GMTED2010 elsewhere, ArcticDEM above 60 N, 3DEP in the
-- United States, EU-DEM across Europe, CDEM in Canada, national models for the UK, Austria,
-- Norway, New Zealand, Australia and Mexico - and ETOPO1 bathymetry for the oceans. So the
-- Pacific reads -4,500 m rather than nothing, Svalbard at 80 N has data where SRTM stops, and
-- the resolution of a given pixel depends on which source covered it. `tile` is the key to the
-- provenance: Tilezen publishes a footprints database naming the source images per area.
--
-- Every row is an array of 360,000 Int16, row-major from the north-west corner. Height of the
-- pixel at (row, col), row counting south from the top:
--
--     elevation[row * 600 + col + 1]
--
-- and that pixel's centre is at `north - row / 6000` degrees latitude, `west + col / 6000`
-- degrees longitude. Metres above the WGS 84 ellipsoid's geoid, as the sources publish them.
--
-- -32768 IS A VOID, AND IN THIS COMPOSITE IT NEVER HAPPENS - not one pixel of it in 839.8
-- billion. SRTM alone is full of voids, mostly where its radar failed on steep terrain, but
-- Tilezen fills every gap from another model. `void_pixels` is kept because the format allows
-- the value and a future release could reintroduce it; today it is 0 everywhere, which is worth
-- knowing before writing a void-handling branch nobody needs. The composite
-- also carries isolated corrupt samples: N14E145, over the Mariana Trench, has 977 pixels of
-- 32767 in a tile whose real range is -4,340 to 496 m, and scattered single pixels elsewhere
-- read 22,768 m or -21,068 m. Of the first 193,824 squares loaded, 22 had an extreme the planet
-- does not have.
--
-- So `elevation` IS THE SOURCE, SAMPLE FOR SAMPLE - nothing is cleaned out of it - and the
-- summary columns describe only the plausible heights. `min_m`, `max_m` and `mean_m` are taken
-- over values in [-12000, 9000], a band generous either side of Challenger Deep at -10,935 m and
-- Everest at 8,849 m. `void_pixels` counts -32768 exactly; `anomalous_pixels` counts everything
-- else that fell outside the band. Do the same in any per-pixel arithmetic of your own:
--
--     arrayFilter(x -> x > -12000 AND x < 9000, elevation)
--
-- That filter cannot catch everything, and min_m/max_m should be read with that in mind. A
-- global threshold cannot tell 8,774 m in Nepal, which is real, from 8,774 m in the Philippines,
-- which is not - and the latter is in N01E122, a tile whose mean is -2,585 m because it is
-- mostly the Celebes Sea and which has exactly two pixels above 3,000 m in 12.97 million. The
-- extremes of a composite of fourteen models include its seams. For anything that turns on a
-- single pixel, check it against the neighbourhood rather than trusting min_m or max_m; for
-- anything aggregate, mean_m over 360,000 samples is not measurably moved by one of them.
--
-- The source overlaps itself twice over and this table does not, so summing over it counts
-- every point on Earth exactly once.
--
--   Within a tile: a .hgt is 3601 x 3601 and covers a whole degree inclusive of both edges, so
--   its last row IS its northern neighbour's first row. Each tile contributes its unique
--   3600 x 3600, cut into thirty-six 600 x 600 squares.
--
--   Across the grid: the mirror indexes tiles by their south-west corner from -90/-180 through
--   +90/+180, which is 181 bands of 361 - one of each too many. N90* would cover latitude 90 to
--   91, which is not a place, and *E180 covers the same ground as *W180. Both are skipped, so
--   the table is 180 x 360 tiles and 2,332,800 squares.
--
-- Mapzen / Tilezen Terrain Tiles, via AWS Open Data. Attribution is required by several of the
-- contributing providers and is reproduced verbatim in elevation/LICENSE-terrain-tiles.txt.
ATTACH TABLE datasets.elevation_tiles UUID '1ab1014c-536e-56d1-b436-179ef70898d4'
(
    -- The one-degree source tile, 'N44W072'. Its south-west corner is (lat_deg, lon_deg).
    tile LowCardinality(String),
    lat_deg Int16,
    lon_deg Int16,
    -- Which of the six-by-six squares of that tile this row is, counting south and east from
    -- the north-west corner.
    sub_row UInt8,
    sub_col UInt8,
    -- The square's own bounds in degrees. north - south = east - west = 1/6.
    north Float64,
    south Float64,
    west Float64,
    east Float64,
    -- The centre, which is what to map or join on.
    lat Float64,
    lon Float64,
    width UInt16,
    height UInt16,
    resolution_arcsec Float32 COMMENT 'One arc-second of longitude; about 30 m at the equator',
    -- Statistics over the real heights only, with voids excluded. A square that is entirely
    -- void has 0 for all three and void_pixels = 360000.
    min_m Int16,
    max_m Int16,
    mean_m Float32,
    void_pixels UInt32 COMMENT 'Pixels equal to -32768, the .hgt no-data value',
    -- Neither a void nor a height the planet has: source artifacts, excluded from the three
    -- statistics above and left untouched in `elevation`. Almost always 0.
    anomalous_pixels UInt32,
    -- Pixels at or below zero. Over the ocean this is the whole square, because the model
    -- carries ETOPO1 bathymetry rather than a flat sea.
    below_sea_pixels UInt32,
    -- 360,000 heights in metres, row-major from the north-west corner. Delta coding is what
    -- makes this affordable: neighbouring heights differ by a metre or two, so the column
    -- compresses about four times against the raw samples where the default codec manages 1.6.
    elevation Array(Int16) CODEC(Delta(2), ZSTD(3)),
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax,
    INDEX idx_max max_m TYPE minmax,
    INDEX idx_min min_m TYPE minmax
)
ENGINE = MergeTree
-- No PARTITION BY. Morton order on the Web Mercator position puts squares that are near each
-- other on the ground near each other on disk, which is what every bounding-box read of an
-- elevation model wants; the minmax indexes on min_m/max_m then let "where is there land above
-- 8,000 m" skip almost everything without a scan.
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
