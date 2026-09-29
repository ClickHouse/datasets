-- Every asteroid and comet JPL has an orbit for: 1.5 million small bodies, from Ceres to the
-- provisional designations discovered last week. One row per body, holding the orbit JPL fits to
-- the observations plus whatever is known about the object physically.
--
-- These are osculating heliocentric elements at `epoch` - a real Keplerian orbit, unlike the mean
-- elements in celestrak_gp - so they can be propagated with two-body geometry for a rough position
-- and must not be for a precise one, because the planets perturb them.
ATTACH TABLE datasets.jpl_sbdb_bodies UUID '6182bb35-950d-565a-80b4-d0b53ff39a6d'
(
    spkid UInt32,                     -- JPL's stable numeric id; the only key that never changes
    full_name String,                 -- '     1 Ceres (A801 AA)' - the source's own spacing, trimmed
    pdes String,                      -- primary designation, e.g. '1' or '2024 YR4'
    name String,                      -- the given name, empty for the great majority
    prefix String,                    -- comet prefix: 'C', 'P', 'D', 'I' for interstellar
    kind LowCardinality(String),      -- 'an'/'au' numbered/unnumbered asteroid, 'cn'/'cu' comet
    neo Bool,                         -- near-Earth object
    pha Bool,                         -- potentially hazardous: an NEO big enough and close enough
    class LowCardinality(String),     -- orbit class: MBA, APO, ATE, AMO, TJN, CEN, TNO, HTC, ...
    -- Nullable, and the only Nullable columns here, because these are measurements rather than
    -- fits: a diameter is known for perhaps one body in ten and an albedo for fewer. Zero would
    -- read as "measured, and it is zero", which is the one thing none of them means.
    h Nullable(Float32),              -- absolute magnitude; smaller is brighter, roughly bigger
    g Nullable(Float32),              -- magnitude slope parameter
    diameter Nullable(Float32),       -- km, where anyone has measured it
    albedo Nullable(Float32),
    rot_per Nullable(Float32),        -- rotation period, hours
    epoch Float64,                    -- Julian date (TDB) the elements are osculating at
    e Float64,                        -- eccentricity
    a Float64,                        -- semi-major axis, au
    q Float64,                        -- perihelion distance, au
    i Float64,                        -- inclination to the ecliptic, degrees
    om Float64,                       -- longitude of the ascending node, degrees
    w Float64,                        -- argument of perihelion, degrees
    ma Float64,                       -- mean anomaly, degrees
    n Float64,                        -- mean motion, degrees/day
    per Float64,                      -- orbital period, days
    moid Float64,                     -- minimum orbit intersection distance with Earth, au
    moid_jup Float64,                 -- the same for Jupiter
    t_jup Float64,                    -- Tisserand parameter w.r.t. Jupiter; < 3 is comet-like
    first_obs Date32,                 -- first and last observation used in the fit
    last_obs Date32,
    n_obs_used UInt32,
    producer LowCardinality(String),  -- who computed the orbit
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY spkid
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 21600;
