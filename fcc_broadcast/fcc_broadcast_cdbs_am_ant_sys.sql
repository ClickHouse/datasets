-- AM antenna systems: one row per pattern of an application (day, night, critical hours, ...),
-- 91,426 rows, with power, RMS field and the site. latitude/longitude are computed from the
-- degree/minute/second fields.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_am_ant_sys UUID 'ec775722-2620-5f0a-bef8-28a3a968939d'
(
    ant_mode LowCardinality(String),             -- char(3): Mode of the complete antenna system. It indicates whether directional or non- directional, number of patterns, etc. For example: DA1,...
    ant_sys_id Int32,                            -- int, NOT NULL: Identifies a specific antenna within a facility.
    application_id Int32,                        -- int, NOT NULL: Uniquely identifies an application
    aug_count Nullable(Int32),                   -- tinyint: The count of the total number of augmentations in the array (minimum = 0; maximum = 28)
    bad_data_switch LowCardinality(String),      -- char(1): Indicates whether some parameters in this record are known to be bad. spaces: no bad data. B: some (undefined) data is known to be bad....
    domestic_pattern LowCardinality(String),     -- char(1): Type of directional antenna pattern, as authorized domestically. T: Theoretical. S: Standard. A: Augmented.
    dummy_data_switch LowCardinality(String),    -- char(1): Indicates whether some of the parameters in this record are assumed values, rather than actual values. Possible values are: spaces:...
    efficiency_restricted Nullable(Float64),     -- float(): Restricted antenna radiation
    efficiency_theoretical Nullable(Float64),    -- float(): The antenna radiation at 1 km from the antenna. Same as RMS Theoritical
    feed_circ_other String,                      -- varchar(255): Text describing the type of feed circuit when the feed circuit is not one of the standard types.
    feed_circ_type LowCardinality(String),       -- char(2): Identifies the type of feed circuit used with the antenna: Series Feed; Folded Unipole; Shunt Feed; Other.
    hours_operation LowCardinality(String),      -- char(1), NOT NULL: The operating hours during which the parameters are used. Values: U: Unlimited (both day and night or portions thereof); N: Nighttime;...
    lat_deg Nullable(Int32),                     -- int: The degrees portion of the latitude
    lat_dir LowCardinality(String),              -- char(1): The direction for the latitude: N for North latitude and S for South.
    lat_min Nullable(Int32),                     -- int: The minutes portion of the latitude
    lat_sec Nullable(Float64),                   -- float(): The seconds portion of the latitude
    lon_deg Nullable(Int32),                     -- int: The degrees portion of the longitude
    lon_dir LowCardinality(String),              -- char(1): The direction for the longitude: W for West longitude and E for East.
    lon_min Nullable(Int32),                     -- int: The minutes portion of the longitude
    lon_sec Nullable(Float64),                   -- float(): The seconds portion of the longitude
    q_factor Nullable(Float64),                  -- float(): Q for the standard pattern formula in 73.150. When this is blank, Q should be computed and used. When this is non-blank (including 0),...
    q_factor_custom_ind LowCardinality(String),  -- ind: Indicates that this record had a custom-entered q-factor in legacy.
    power Nullable(Float64),                     -- float(): Nominal Power (Night)
    rms_augmented Nullable(Float64),             -- float(): RMS is the root-mean-square of the augmented standard radiation pattern in all directions in the horizontal plane in mV/m at 1 km....
    rms_standard Nullable(Float64),              -- float(): The RMS of the standard radiation pattern in all directions in the horizontal plane computed by 73.150
    rms_theoretical Nullable(Float64),           -- float(): The root-mean-square of the radiation pattern in all directions in the horizontal plane in mV/m at 1 km, computed by formula in 73.150....
    tower_count Nullable(Int32),                 -- tinyint: The total number of towers in the array: (1 for Non-Directional; up to 17 for Directional).
    eng_record_type LowCardinality(String),      -- char(1): Flag indicating the type of Engineering record this is.A: Archive C: Current
    biased_lat Nullable(Float64),                -- float(): Digital Latitude: Calculated value; (latitude degrees +90) + (lat_min/60) + (lat_sec/3600). Used for indexing. Eliminates negative values
    biased_long Nullable(Float64),               -- float()
    mainkey String,                              -- char(16): Primary Key in legacy database. Not maintained in CDBS.
    am_dom_status LowCardinality(String),        -- char(1): Engineering status of record
    lat_whole_secs Nullable(Int32),              -- int: Latitude, expressed in seconds
    lon_whole_secs Nullable(Int32),              -- int: Longitude, expressed in seconds
    ant_dir_ind LowCardinality(String),          -- char(1): Indicates whether the antenna is directional or not
    grandfathered_ind LowCardinality(String),    -- char(1): Indicates whether or not the rules are grandfathered
    specified_hrs_range String,                  -- varchar(25): Additional information to be included on AM authorization for stations that operate during specified hours
    augmented_ind LowCardinality(String),        -- char(1): Indicates if the antenna is augmented Y or not N.
    last_change_date Nullable(Date32),           -- datetime
    -- Decimal degrees, from the DMS fields. NULL where the degrees are missing.
    latitude Nullable(Float64) ALIAS (lat_deg + ifNull(lat_min, 0) / 60 + ifNull(lat_sec, 0) / 3600) * if(lat_dir = 'S', -1, 1),
    longitude Nullable(Float64) ALIAS (lon_deg + ifNull(lon_min, 0) / 60 + ifNull(lon_sec, 0) / 3600) * if(lon_dir = 'E', 1, -1),
    snapshot_date Date                           -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (application_id, ant_sys_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
