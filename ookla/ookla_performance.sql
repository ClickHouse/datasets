-- Ookla Speedtest open data: every Speedtest result since 2019, aggregated into Bing Maps zoom-16
-- tiles (roughly 610 m square at the equator) and published a quarter at a time.
--
-- A row is one tile in one quarter for one access type, not one test. Ookla aggregates before
-- publishing: there are no individual results, no client identifiers and no ISP names here, only
-- how many tests and how many distinct devices contributed to the tile's averages. 'tests' is the
-- weight of every average in the row, and a tile with one test is one person's single measurement
-- - most of the tails in this data are tiles like that, so weight by 'tests' or filter on it.
--
-- avg_lat_ms is idle latency, measured before the transfer starts. avg_lat_down_ms and
-- avg_lat_up_ms are latency *under load* in each direction, which Ookla only began publishing in
-- 2022Q3; they are null for every earlier quarter rather than zero, because an unmeasured value
-- and a measured zero are different things.
--
-- tile_x and tile_y are the centroid of 'tile'. The 2019 and 2020 files do not carry them, so the
-- loader computes them from the polygon for every quarter - verified exact against the published
-- values on 6,364,159 rows of 2025Q1.
--
-- The sort key leads with type and quarter because a tile means nothing across access types and
-- almost every question is "this quarter" or "this quarter against that one". quadkey last keeps
-- tiles that are near each other on the planet near each other on disk: a quadkey is a z-order
-- curve, so a prefix is a square region, and 'quadkey LIKE '0313%'' is a range scan.
ATTACH TABLE datasets.ookla_performance UUID 'b8deb987-3aa7-55a8-bbc5-fbd325df11c9'
(
    type LowCardinality(String),                -- 'fixed' (wired broadband) or 'mobile' (cellular)
    quarter_start Date,                         -- first day of the quarter the tests fall in
    quadkey String,                             -- Bing Maps zoom-16 tile key, 16 characters
    tile String,                                -- WKT polygon of the same tile
    tile_x Float64,                             -- centroid longitude
    tile_y Float64,                             -- centroid latitude
    avg_d_kbps UInt32,                          -- mean download, kbit/s
    avg_u_kbps UInt32,                          -- mean upload, kbit/s
    avg_lat_ms UInt32,                          -- mean idle latency, ms
    avg_lat_down_ms Nullable(UInt32),           -- mean loaded latency downstream; null before 2022Q3
    avg_lat_up_ms Nullable(UInt32),             -- mean loaded latency upstream; null before 2022Q3
    tests UInt32,                               -- tests contributing to this row
    devices UInt32                              -- distinct devices contributing to this row
)
ENGINE = MergeTree
ORDER BY (type, quarter_start, quadkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
