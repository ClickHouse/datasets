-- The orbit plots the authors published, 4,720 of them, as PNG.
--
--     SELECT image FROM datasets.three_body_pictures
--     WHERE orbit_id = 1 AND kind = 'real_space'
--
-- Two per orbit for the three oldest catalogues: the path in real space, and the path on the
-- shape sphere - the two-dimensional surface whose points are triangle shapes, on which a
-- periodic orbit is a closed curve and the three punctures are the two-body collisions. The
-- 135,445 non-hierarchical orbits and the 10,059 three-dimensional ones have no published
-- pictures; three_body_trajectories is how you draw those.
--
-- CODEC(NONE) on the blob: PNG is already deflated and running LZ4 over it costs processor
-- time on every read for a fraction of a percent.
ATTACH TABLE datasets.three_body_pictures UUID 'cd080a47-dc7e-5c64-9141-ad8a129e9c9a'
(
    orbit_id UInt32,
    kind LowCardinality(String),            -- 'real_space' or 'shape_sphere'
    filename String,
    bytes UInt32,
    image String CODEC(NONE)
)
ENGINE = ReplacingMergeTree
ORDER BY (orbit_id, kind)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
