-- FM engineering: one row per FM application's technical record (209,371) - transmitter site,
-- effective radiated power, antenna height, class. eng_record_type 'C' is current, 'A' archived.
-- latitude/longitude are computed from the degree/minute/second fields (NAD27 as filed).
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_fm_eng_data UUID 'e59b390e-d64c-5d4c-a2af-cd0c99ea3545'
(
    ant_input_pwr Nullable(Float64),             -- float(): The input power, in dBk, of the antenna.
    ant_max_pwr_gain Nullable(Float64),          -- float(): The maximum amount of power gain, in dB, associated with the antenna.
    ant_polarization LowCardinality(String),     -- char(1): Indicates the polarization properties of the proposed antenna: horizontally polarized; circularly polarized; elliptically polarized.
    ant_rotation Nullable(Float64),              -- float(): The rotation, in whole degrees, associated with an FX off the shelf directional antenna antenna_id Identifies a specific antenna make...
    antenna_id Nullable(Int32),                  -- int
    antenna_type LowCardinality(String),         -- char(1): The type of the antenna in use: Directional "off the shelf"; Directional Composite (multiple antennas); Non-Directional
    application_id Int32,                        -- int, NOT NULL: Uniquely identifies an application.
    asd_service LowCardinality(String),          -- char(2): The type of record, or the type of service represented by this record. FA,FM,FS,FX,FR,FB
    asrn_na_ind LowCardinality(String),          -- ind: ASRN Number Not Applicable Indicator
    asrn Nullable(Int32),                        -- int: Unique ASRN number assigned to a registered tower
    avg_horiz_pwr_gain Nullable(Float64),        -- float()
    biased_lat Nullable(Float64),                -- float(): Digital Latitude: Calculated value; (latitude degrees +90) + (lat_min/60) + (lat_sec/3600). Used for indexing. Eliminates negative values
    biased_long Nullable(Float64),               -- float(): Digital Longitude, Calculated value: (degrees+180) + (minutes/60) + (seconds/3600). Used for indexing. Eliminates negative values
    border_code LowCardinality(String),          -- char(1): Indicates whether the coordinates are sufficiently close to an international border that an agreement w/ a foreign country is applicable.
    border_dist Nullable(Float64),               -- float(): The distance to the nearest point on the international border, in Km. If the coordinates are not in a border area, this is left blank.
    docket_num String,                           -- varchar(20): The docket number of a hearing or rulemaking associated with this record.
    effective_erp Nullable(Float64),             -- float(): Effective ERP
    elev_amsl Nullable(Float64),                 -- float(): Elevation, in meters, of site above mean sea level
    elev_bldg_ag Nullable(Float64),              -- float()
    eng_record_type LowCardinality(String),      -- char(1): Flag indicating the type of Engineering record this is.
    facility_id Int32,                           -- int, NOT NULL: Uniquely identifies a facility.
    fm_dom_status LowCardinality(String),        -- varchar(6): The domestic status of the record
    gain_area Nullable(Float64),                 -- float(): The gain area, in square miles, resulting from the proposed changes for the 60 dBu contour.
    haat_horiz_rc_mtr Nullable(Float64),         -- float(): The horizontal height, in meters, of the radiation center above average terrain.
    haat_vert_rc_mtr Nullable(Float64),          -- float(): The radiation center above ground of the vertically polarized antenna, in meters.
    hag_horiz_rc_mtr Nullable(Float64),          -- float(): The radiation center above ground of the horizontally polarized antenna, in
    hag_overall_mtr Nullable(Float64),           -- float(): The height, in meters, of the overall antenna structure above ground.
    hag_vert_rc_mtr Nullable(Float64),           -- float(): The vertical height, in meters, of the radiation center above the ground.
    horiz_bt_erp Nullable(Float64),              -- float(): The maximum ERP, in kW, in the plane of the tilted beam, horizontal horiz_erp The effective radiated power in the horizontal plane for a...
    horiz_erp Nullable(Float64),                 -- float()
    lat_deg Nullable(Int32),                     -- int: Reference Point, latitude degrees
    lat_dir LowCardinality(String),              -- char(1): The direction for the latitude: N for North latitude and S for South.
    lat_min Nullable(Int32),                     -- int: Reference Point, latitude minutes
    lat_sec Nullable(Float64),                   -- float(): Reference Point, latitude seconds
    lon_deg Nullable(Int32),                     -- int: Reference point, longitude Degrees
    lon_dir LowCardinality(String),              -- char(1): The direction for the longitude: E for East or W for West..
    lon_min Nullable(Int32),                     -- int: Reference point, longitude minutes
    lon_sec Nullable(Float64),                   -- float(): Reference point, longitude seconds
    loss_area Nullable(Float64),                 -- float(): The loss area, in square kilometers, resulting from the proposed changes for the 60 dBu contour.
    max_ant_pwr_gain Nullable(Float64),          -- float()
    max_haat Nullable(Float64),                  -- float(): The maximum HAAT in any direction, based on the higher of the horizontally polarized or vertially polarized RCAMSL, in meters. This will...
    max_horiz_erp Nullable(Float64),             -- float(): The maximum effective radiated power, measured in kilowatts
    max_vert_erp Nullable(Float64),              -- float(): The maximum effective radiated power with beam tilt for a vertically polarized antenna, measured in kilowatts
    multiplexor_loss Nullable(Float64),          -- float()
    power_output_vis_kw Nullable(Float64),       -- float(): Visual transmitter output power in kilowatts
    predict_coverage_area Nullable(Float64),     -- float()
    predict_pop Nullable(Int32),                 -- int
    rcamsl_horiz_mtr Nullable(Float64),          -- float(): The height of the radiation center above mean sea level, measured in meters
    rcamsl_vert_mtr Nullable(Float64),           -- float(): The height of the radiation center above mean sea level for a vertically polarized antenna, measured in meters
    station_class LowCardinality(String),        -- varchar(2)
    terrain_data_src LowCardinality(String),     -- char(1)
    vert_bt_erp Nullable(Float64),               -- float(): The maximum ERP, in kW, in the plane of the tilted beam, vertical polarization.
    vert_erp Nullable(Float64),                  -- float(): The effective radiated power for a vertically polarized antenna, measured in kilowatts.
    num_sections Nullable(Int32),                -- int: Antenna Number of Sections
    present_area Nullable(Float64),              -- float()
    percent_change Nullable(Float64),            -- float()
    spacing Nullable(Float64),                   -- float(): Spacing between sections (wavelegnth)
    terrain_data_src_other String,               -- varchar(255)
    trans_power_output Nullable(Float64),        -- float(): Transmitter power output
    mainkey String,                              -- char(16): Mainkey was the PK of mm; needed to link up records post conversion
    lat_whole_secs Nullable(Int32),              -- int
    lon_whole_secs Nullable(Int32),              -- int
    station_channel Nullable(Int32),             -- int: Station Channel station_class The class of an FM station based on power and antenna height as per FCC rules. For FM: A, B1, B, C3, C2, C1, C
    lic_ant_make LowCardinality(String),         -- varchar(3): The make of an antenna (from a license form)
    lic_ant_model_num String,                    -- varchar(60): The model number of an antenna (from a license form)
    min_horiz_erp Nullable(Float64),             -- float(): Minimum Effective Radiated Power in the Horizontal Plane
    haat_horiz_calc_ind LowCardinality(String),  -- char(1): Indicates whether the HAAT (horizontal) field has been calculated or not, Y/N (actually 'Y' or NULL)
    erp_w Nullable(Int32),                       -- int: Effective radiated power in Watts.
    trans_power_output_w Nullable(Int32),        -- int: Trans power output in Watts
    market_group_num String,                     -- varchar(7): The market group for an auction application.
    last_change_date Nullable(Date32),           -- datetime: The date this record was last updated.
    -- Decimal degrees, from the DMS fields. NULL where the degrees are missing.
    latitude Nullable(Float64) ALIAS (lat_deg + ifNull(lat_min, 0) / 60 + ifNull(lat_sec, 0) / 3600) * if(lat_dir = 'S', -1, 1),
    longitude Nullable(Float64) ALIAS (lon_deg + ifNull(lon_min, 0) / 60 + ifNull(lon_sec, 0) / 3600) * if(lon_dir = 'E', 1, -1),
    snapshot_date Date                           -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (facility_id, application_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
