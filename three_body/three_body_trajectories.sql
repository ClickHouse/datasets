-- Each orbit integrated over exactly one period, sampled at 1,025 equally spaced times.
--
-- 455 million rows: 148,137 orbits, three bodies, 1,025 samples. This is the dataset you plot.
--
--     SELECT x, y FROM datasets.three_body_trajectories
--     WHERE orbit_id = 1 AND body = 1 ORDER BY step
--
-- `step` runs 0 to 1024 inclusive, and the time is not stored because it is implied:
-- **t = step * period / 1024**, with the period in three_body_orbits. Storing it would have
-- cost four gigabytes to repeat a multiplication.
--
-- Step 0 is the published initial condition exactly. Step 1024 is where one period of
-- integration arrived, which for a periodic orbit should be step 0 again; `return_error` in
-- three_body_orbits says how close it got, and for the unstable long-period orbits the answer
-- is sometimes "not very". That is a property of the published data, not of the arithmetic.
--
-- Integrated with Dormand-Prince 5(4), adaptive, rtol 1e-12, nothing softened. The whole
-- catalogue is about nine minutes of one core.
ATTACH TABLE datasets.three_body_trajectories UUID 'e0a2f3e9-be99-5174-94b4-5289dce61228'
(
    orbit_id UInt32,
    body UInt8,                             -- 1, 2 or 3, as the catalogues number them
    step UInt16,                            -- 0 to 1024
    x Float64,
    y Float64,
    z Float64,                              -- identically zero in the four planar families
    vx Float64,
    vy Float64,
    vz Float64
)
ENGINE = MergeTree
ORDER BY (orbit_id, body, step)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
