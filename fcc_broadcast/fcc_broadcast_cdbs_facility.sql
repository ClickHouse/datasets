-- Every broadcast facility CDBS knew: 109,812 of them - full-power and low-power TV, FM, AM, translators,
-- boosters, and the dead, deleted and never-built alongside the living. One row per facility_id.
--
-- The mailing street address and ZIP are not loaded (fac_address1/2, fac_zip1/2): for a station held by
-- an individual they are that person's address. The mailing city and state are kept.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_facility UUID '379af8b4-36cc-5c33-9cf3-48703f608ed2'
(
    comm_city String,                       -- city: The city of the facility's "community served"
    comm_state LowCardinality(String),      -- state: The state of the facility's "community served"
    eeo_rpt_ind LowCardinality(String),     -- ind: Indicates whether the station plans to or does employ five or more employees and therefore should submit equal employment opportunity...
    fac_callsign String,                    -- callsign: The call sign of the facility/station
    fac_channel Nullable(Int32),            -- int: Channel number
    fac_city String,                        -- city: The city in which the facility is located. Also considered the Mailing City of the facility
    fac_country LowCardinality(String),     -- country: The country of the station
    fac_frequency Nullable(Float64),        -- float(): The frequency assigned to the station
    fac_service LowCardinality(String),     -- char(2): Identifies the service which the facility supports
    fac_state LowCardinality(String),       -- state: The state in which the facility is located. The state of the mailing address.
    fac_status_date Nullable(Date32),       -- datetime: The date the facility status took effect
    fac_type LowCardinality(String),        -- varchar(3): The type of the facility
    facility_id Int32,                      -- int, NOT NULL: Uniquely identifies a facility
    lic_expiration_date Nullable(Date32),   -- datetime: The date on which the FCC license or CP building permit expires
    fac_status LowCardinality(String),      -- varchar(5): The facility status contains the last status of the facility application processing: CP granted, license granted, STA granted, cancelled/deleted, ...
    station_type LowCardinality(String),    -- char(1): Identifies the station as a main or an auxiliary
    assoc_facility_id Nullable(Int32),      -- int: The facility ID "associated" with the FX station (meaning, the facility_id that this FX station rebroadcasts)
    callsign_eff_date Nullable(Date32),     -- datetime: The date the callsign became effective
    tsid_ntsc Nullable(Int32),              -- int: The assigned unique analog Transport Stream Identifier.
    tsid_dtv Nullable(Int32),               -- int: The assigned unique digital Transport Stream Identifier.
    digital_status LowCardinality(String),  -- char(1): The digital status of the facility, D for Digital, H for Hybrid.
    sat_tv LowCardinality(String),          -- char(1): To designate satellite tv stations
    network_affil String,                   -- varchar(100)
    nielsen_dma String,                     -- varchar(60)
    tv_virtual_channel Nullable(Int32),     -- int
    last_change_date Nullable(Date32),      -- datetime: The date this record was last updated.
    snapshot_date Date                      -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY facility_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
