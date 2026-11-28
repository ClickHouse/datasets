-- TV engineering: one row per TV application's technical record (126,641) - transmitter site,
-- ERP, antenna height, channel, directional antenna. eng_record_type 'C' is current, 'A' archived.
-- latitude/longitude are computed from the degree/minute/second fields.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_tv_eng_data UUID 'c2957d54-467f-5479-a846-6ba1ed59fbfc'
(
    ant_input_pwr Nullable(Float64),          -- float(18): The input power, in dBk, of the antenna.
    ant_max_pwr_gain Nullable(Float64),       -- float(18): The maximum amount of power gain, in dB, associated with the antenna.
    ant_polarization LowCardinality(String),  -- char(1): Indicates the polarization properties of the proposed antenna: horizontally polarized; circularly polarized; elliptically polarized.
    antenna_id Nullable(Int32),               -- int: Identifies a specific antenna make and model
    antenna_type LowCardinality(String),      -- char(1): The type of the antenna in use: Directional "off the shelf"; Directional Composite (multiple antennas); Non-Directional
    application_id Int32,                     -- int, NOT NULL: Uniquely identifies an application.
    asrn_na_ind LowCardinality(String),       -- varchar(1): ASRN Number Not Applicable Indicator
    asrn Nullable(Int32),                     -- int: Unique ASRN number assigned to a registered tower
    aural_freq Nullable(Float64),             -- float(18): The Authorized frequency of the carrier which is modulated by aural information
    avg_horiz_pwr_gain Nullable(Float64),     -- float(18): The average (RMS) horizontal plan power gain, in dB, of the antenna.
    biased_lat Nullable(Float64),             -- float(18): Digital Latitude: Calculated value; (latitude degrees +90) + (lat_min/60) + (lat_sec/3600). Used for indexing. Eliminates negative values
    biased_long Nullable(Float64),            -- float(18): Digital Longitude, Calculated value: (degrees+180) + (minutes/60) + (seconds/3600). Used for indexing. Eliminates negative values...
    border_code LowCardinality(String),       -- char(1)
    carrier_freq Nullable(Float64),           -- float(18): The center of the carrier frequency band assigned to a station or lower limits of the frequency band when no discrete frequencies are...
    docket_num String,                        -- varchar(20): The Docket number of a hearing or rulemaking associated with this record.
    effective_erp Nullable(Float64),          -- float(18): Effective ERP
    electrical_deg Nullable(Float64),         -- float(18): Degrees electrical for antennas with beam tilt.
    elev_amsl Nullable(Float64),              -- float(18): Elevation, in meters, of site above mean sea level
    elev_bldg_ag Nullable(Float64),           -- float(18)
    eng_record_type LowCardinality(String),   -- char(1): Flag indicating the type of Engineering record this is.
    fac_zone LowCardinality(String),          -- varchar(3): The zone of the Principal Community a TV Facility is serving. Can be either I, II, or III
    facility_id Int32,                        -- int, NOT NULL: Uniquely identifies a facility.
    freq_offset LowCardinality(String),       -- char(1): the frequency offset expressed as a plus, minus, zero, or none
    gain_area Nullable(Float64),              -- float(18)
    haat_rc_mtr Nullable(Float64),            -- float(18): The height, in meters, of the radiation center above average terrain.
    hag_overall_mtr Nullable(Float64),        -- float(18): The absolute overall height above ground to the top of the tower structure including the antenna and lighting, measured in meters
    hag_rc_mtr Nullable(Float64),             -- float(18): The height, in meters, of the radiation center above ground.
    horiz_bt_erp Nullable(Float64),           -- float(18): The maximum ERP, in kW, in the plane of the tilted beam, horizontal
    lat_deg Nullable(Int32),                  -- int: Reference Point, latitude degrees
    lat_dir LowCardinality(String),           -- char(1): The direction for the latitude: N for North latitude and S for South.
    lat_min Nullable(Int32),                  -- int: Reference Point, latitude minutes
    lat_sec Nullable(Float64),                -- float(18): Reference Point, latitude seconds
    lon_deg Nullable(Int32),                  -- int: Reference point, longitude Degrees
    lon_dir LowCardinality(String),           -- char(1): The direction for the longitude: E for East or W for West..
    lon_min Nullable(Int32),                  -- int: Reference point, longitude minutes lon_sec Reference point, longitude seconds
    lon_sec Nullable(Float64),                -- float(18)
    loss_area Nullable(Float64),              -- float(18)
    max_ant_pwr_gain Nullable(Float64),       -- float(18)
    max_erp_dbk Nullable(Float64),            -- float(18): The maximum effective radiated power, measured in decibels over 1 kilowatt.
    max_erp_kw Nullable(Float64),             -- float(18): The maximum effective radiated power, measured in kilowatts
    max_haat Nullable(Float64),               -- float(18): The maximum HAAT in any direction, based on the higher of the horizontally polarized or vertically polarized RCAMSL, in meters. This...
    mechanical_deg Nullable(Float64),         -- float(18): Degrees mechanical for antennas with beam tilt.
    multiplexor_loss Nullable(Float64),       -- float(18): The amount of loss, in dB, in the signal attributable to the multiplexer (if
    power_output_vis_dbk Nullable(Float64),   -- float(18): Visual transmitter output power in decibels above 1 kilowatt
    power_output_vis_kw Nullable(Float64),    -- float(18): Visual transmitter output power in kilowatts
    predict_coverage_area Nullable(Float64),  -- float(18)
    predict_pop Nullable(Int32),              -- int
    terrain_data_src_other String,            -- varchar(255)
    terrain_data_src LowCardinality(String),  -- char(3)
    tilt_towards_azimuth Nullable(Float64),   -- float(18): The antenna tilt toward azimuth in degrees.
    true_deg Nullable(Float64),               -- float(18): Degrees true for antennas w/ mechanical beam tilt.
    tv_dom_status LowCardinality(String),     -- varchar(6): The domestic status of the record
    upperband_freq Nullable(Float64),         -- float(18): The upper limit of the frequency band when band limits are indicated
    vert_bt_erp Nullable(Float64),            -- float(18): The maximum ERP, in kW, in the plane of the tilted beam, vertical polarization.
    visual_freq Nullable(Float64),            -- float(18): The Authorized frequency of the carrier which is modulated by picture
    vsd_service LowCardinality(String),       -- char(2): The type of record, or the type of service represented by this record. TV,DT,TX,TB,TR,TA
    rcamsl_horiz_mtr Nullable(Float64),       -- float(18): The height of the radiation center above mean sea level, measured in meters
    ant_rotation Nullable(Float64),           -- float(18): The rotation, in whole degrees, associated with an FX off the shelf directional antenna
    input_trans_line Nullable(Float64),       -- float(18): Input to transmission line (dBk)
    max_erp_to_hor Nullable(Float64),         -- float(18)
    trans_line_loss Nullable(Float64),        -- float(18): Transmission line power loss
    lottery_group Nullable(Int32),            -- int: Integer lottery group id: legacy data only
    analog_channel Nullable(Int32),           -- int: The Analog channel (Filled in for DTV only)
    lat_whole_secs Nullable(Int32),           -- int
    lon_whole_secs Nullable(Int32),           -- int
    max_erp_any_angle Nullable(Float64),      -- float(18)
    station_channel Nullable(Int32),          -- int: Station Channel
    lic_ant_make LowCardinality(String),      -- varchar(3): The make of an antenna (from a license form)
    lic_ant_model_num String,                 -- varchar(60): The model number of an antenna (from a license form)
    dt_emission_mask LowCardinality(String),  -- char(1): Out-of-band spectral emission mask that the station will comply with. Values: 'S' = Simple, and 'T' = Stringent.
    site_number Nullable(Int32),              -- tinyint, NOT NULL
    elevation_antenna_id Nullable(Int32),     -- int
    last_change_date Nullable(Date32),        -- datetime: The date this record was last updated.
    -- Decimal degrees, from the DMS fields. NULL where the degrees are missing.
    latitude Nullable(Float64) ALIAS (lat_deg + ifNull(lat_min, 0) / 60 + ifNull(lat_sec, 0) / 3600) * if(lat_dir = 'S', -1, 1),
    longitude Nullable(Float64) ALIAS (lon_deg + ifNull(lon_min, 0) / 60 + ifNull(lon_sec, 0) / 3600) * if(lon_dir = 'E', 1, -1),
    snapshot_date Date                        -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (facility_id, application_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
