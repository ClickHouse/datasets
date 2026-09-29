-- The satellite catalog: every object ever tracked in Earth orbit, back to Sputnik's rocket body in
-- 1957, whether it is still up there or not. One row per catalog number.
--
-- This is the table that says what an object *is* - who launched it, from where, when, what kind of
-- thing it is, and when it came down - while celestrak_gp says where it was going.
ATTACH TABLE datasets.celestrak_satcat UUID '45b4f9f9-b860-5d4e-98b8-426c4353e352'
(
    norad_cat_id UInt32,
    object_name String,
    object_id String,                 -- international designator
    object_type LowCardinality(String),   -- PAY(load), R/B (rocket body), DEB(ris), UNK
    ops_status_code LowCardinality(String),
    owner LowCardinality(String),     -- launching state or organisation
    launch_date Date32,               -- 1957 onwards, so Date32 rather than Date
    launch_site LowCardinality(String),
    decay_date Date32,                -- the epoch date when the object is still in orbit
    period Float32,                   -- minutes
    inclination Float32,              -- degrees
    apogee Int32,                     -- km above the equator
    perigee Int32,
    rcs Float32,                      -- radar cross-section, m^2; zero where unmeasured
    data_status_code LowCardinality(String),
    orbit_center LowCardinality(String),
    orbit_type LowCardinality(String),
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY norad_cat_id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 1800;
