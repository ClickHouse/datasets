-- Where every spacecraft was, once a day, for as long as JPL tracked it. One row is one spacecraft
-- at one instant: a position and a velocity relative to the solar system barycentre, in the
-- ecliptic frame of J2000.
--
-- Daily sampling is a deliberate choice and it decides what this table is for. It draws an
-- interplanetary trajectory well - a cruise, a gravity assist, a spiral out to Jupiter - and it
-- says nothing useful about a spacecraft in orbit around something, because an orbiter going round
-- Mars every two hours is sampled once per twelve orbits at an arbitrary phase. For that, query
-- Horizons directly at the step size the question needs; this table is the shape of the journey.
ATTACH TABLE datasets.jpl_horizons_vectors UUID 'c4828008-92d5-5728-a251-615032ce795b'
(
    spkid Int32,
    time DateTime64(3),               -- TDB, not UTC: Horizons works in barycentric dynamical time
    jdtdb Float64,                    -- the same instant as the Julian date the source printed
    x Float64,                        -- km from the solar system barycentre, ecliptic J2000
    y Float64,
    z Float64,
    vx Float64,                       -- km/s
    vy Float64,
    vz Float64,
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
-- Spacecraft first, then time: a trajectory is read along one craft, never across all of them at
-- one instant.
ORDER BY (spkid, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
