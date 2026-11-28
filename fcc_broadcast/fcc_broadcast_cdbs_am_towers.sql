-- The towers of each AM antenna system, 114,574 rows: field ratio, phasing, spacing and orientation
-- are the parameters of the directional array, from which its pattern is computed.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_am_towers UUID 'a8a3dc75-cd0a-5630-b435-a40d1834c04e'
(
    ant_sys_id Int32,                          -- int, NOT NULL: Identifies a specific antenna within a facility.
    asrn_id Nullable(Int32),                   -- int: Unique ASRN number assigned to a registered tower. ASRN==Antenna Site Registration Number, and is obtained from ASRS (Antenna Site...
    elec_hgt_deg Nullable(Float64),            -- float(): The height of the radiator in electrical degrees, normally not the height above ground. Usually it is the height above insulator without...
    field_ratio Nullable(Float64),             -- float(): The ratio of the field radiated by each tower.
    hag_no_obst Nullable(Float64),             -- float(): Overall height above ground (without obstruction lighting)
    hgt_overall_mtr Nullable(Float64),         -- float(): Overall Height Above Ground Include Obstruction Lighting
    hgt_rad_ab Nullable(Float64),              -- float(): Overall height of radiator above base insulator, or above base, if grounded
    hgt_radiator_mtr Nullable(Float64),        -- float(): Height of antenna radiator in meter
    orientation_deg Nullable(Float64),         -- float(): The orientation of this tower, in electrical degrees, from the origin or from the immediately preceding tower, depending on the value of...
    phasing_deg Nullable(Float64),             -- float(): The relative phasing for this tower in electrical degrees. Range: -360 to +360.
    rad_hgt_deg Nullable(Float64),             -- float(): The height of antenna radiator in degrees.
    spacing_deg Nullable(Float64),             -- float(): The spacing of this tower, in electrical degrees, from the origin or from the immediately preceding tower, depending on the value of the...
    top_loaded_switch LowCardinality(String),  -- char(1): Indicates whether this tower is a normal tower, top-loaded, or sectionalized. Values: blank or 0: normal tower; . 1: top-loaded tower; 2...
    topload_a Nullable(Float64),               -- float(): Value dependent on the value of Top-Loaded/Sectionalized Switch (T/LSS). T/LSS = 1: "A" in top-loaded formula (73.160(b)); stored in...
    topload_b Nullable(Float64),               -- float(): Value dependent on the value of Top-Loaded/Sectionalized Switch (T/LSS).T/LSS = 1: "B" in top-loaded formula (73.160(b)); stored in...
    topload_c Nullable(Float64),               -- float(): Value dependent on the value of Top-Loaded/Sectionalized Switch (T/LSS). T/LSS = 1: C is not used. T/LSS = 2: "C" in the sectionalized...
    topload_d Nullable(Float64),               -- float(): Value dependent on the value of Top-Loaded/Sectionalized Switch (T/LSS). T/LSS = 1: D is not used. T/LSS = 2: "D" in the sectionalized...
    tower_num Int32,                           -- tinyint, NOT NULL: Sequential number of tower (1..17)
    tower_pl_codes String,                     -- varchar(40): Paragraph numbers identifying painting and lighting requirements for towers. Formerly included on authorizations. tower_ref_switch...
    tower_ref_switch LowCardinality(String),   -- char(1)
    asrn_na_ind LowCardinality(String),        -- ind
    topload_apparent_hgt Nullable(Float64),    -- float(): Toploaded/Sectionalized Antenna Apparent height
    faa_notified_ind LowCardinality(String),   -- ind: Indicates whether the FAA has been notified re this tower
    tower_type LowCardinality(String),         -- char(1)
    last_update_date Nullable(Date32),         -- datetime: The date this record was last updated.
    snapshot_date Date                         -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (ant_sys_id, tower_num)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
