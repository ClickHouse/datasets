-- AM station-level engineering: class, schedule, time zone. 39,321 rows, one per application.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_am_eng_data UUID 'a082eab3-fff9-5494-aef4-550d2393448f'
(
    ant_monitor String,                         -- name: The manufacturer of the antenna monitor equipment: Data entered by hand currently from license form.
    application_id Int32,                       -- int, NOT NULL: Uniquely identifies an application.
    broadcast_schedule LowCardinality(String),  -- char(1): A one character code for a broadcast schedule; D for Daytime only, N for nighttime only, U for unlimited, L for limited times, and H for...
    encl_fence_dist Nullable(Float64),          -- float()
    facility_id Int32,                          -- int, NOT NULL: Uniquely identifies a facility
    sampl_sys_ind LowCardinality(String),       -- ind: Indicates whether a system is used to monitor the operation of a directional
    station_class LowCardinality(String),       -- char(1): Identifies the class of the station. A, B, C, or D
    time_zone LowCardinality(String),           -- char(1): A code for the Time zone of the station. Can be 1-7.
    region_2_class LowCardinality(String),      -- char(1): Class of the station as notified to the IFRB pursusant to the Region 2 MF Broadcasting Agreement. Class can be A, B, or C.
    am_dom_status LowCardinality(String),       -- char(1): Engineering status of record
    old_station_class LowCardinality(String),   -- char(2): Legacy station class
    specified_hours String,                     -- varchar(255): Specified hours for the broadcast schedule
    feed_circ_other String,                     -- varchar(255)
    feed_circ_type LowCardinality(String),      -- varchar(2)
    last_update_date Nullable(Date32),          -- datetime: The date this record was last updated.
    snapshot_date Date                          -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (facility_id, application_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
