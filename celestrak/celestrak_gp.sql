-- Orbital elements for everything in Earth orbit that the US Space Force tracks publicly, as
-- CelesTrak republishes them. One row is one element set for one object at one epoch - a snapshot of
-- where an orbit was and where it was heading, in the mean-elements form that SGP4 propagates.
--
-- CelesTrak serves only the current elements. This table keeps every set it has ever served, so the
-- history is ours and not theirs: orbits decaying, stations reboosting, constellations raising
-- themselves into their shells. A set is identified by (norad_cat_id, epoch) and is only ever
-- inserted once.
--
-- These are mean elements in the TEME frame, and they mean nothing without SGP4 - they are not
-- osculating elements and cannot be turned into a position by Keplerian geometry. Propagate them
-- with the model they were fitted for, and only near their epoch.
ATTACH TABLE datasets.celestrak_gp UUID '03d03811-8f1c-5e13-99ad-68264d2e34a5'
(
    norad_cat_id UInt32,              -- catalog number; 6 digits since 2026-07-11, see the README
    epoch DateTime64(6),              -- UTC epoch the elements are fitted to
    object_name String,
    object_id String,                 -- international designator, e.g. '1964-063C'
    mean_motion Float64,              -- revolutions per day
    eccentricity Float64,
    inclination Float64,              -- degrees
    ra_of_asc_node Float64,           -- degrees
    arg_of_pericenter Float64,        -- degrees
    mean_anomaly Float64,             -- degrees
    ephemeris_type UInt8,
    classification_type LowCardinality(String),
    element_set_no UInt16,
    rev_at_epoch UInt32,
    bstar Float64,                    -- SGP4 drag term, 1/earth radii
    mean_motion_dot Float64,
    mean_motion_ddot Float64,
    source LowCardinality(String),    -- the CelesTrak GROUP this set was collected from
    retrieved_at DateTime             -- when we fetched it, not when it was computed
)
ENGINE = ReplacingMergeTree(retrieved_at)
-- Object first: every question here starts by naming a satellite and then looking along its time.
ORDER BY (norad_cat_id, epoch)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 1800;
