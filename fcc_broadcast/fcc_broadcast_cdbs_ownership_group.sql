-- Which stations each ownership report covers: 613,623 rows.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_ownership_group UUID 'dc83581a-91cb-5c8d-b344-aada82377300'
(
    ownership_group_id Nullable(Int32),    -- int, NOT NULL: A unique number assigned by the system
    main_application_id Int32,             -- int, NOT NULL: Uniquely identifies an application
    fac_callsign String,                   -- varchar(12): Call sign of the station
    facility_id Int32,                     -- int, NOT NULL: Facility id of the station
    fac_service LowCardinality(String),    -- varchar(2): Class of Service (AM, FM, TV)
    comm_city String,                      -- varchar(20): City where the station is located
    comm_state LowCardinality(String),     -- varchar(2): State where the station is located
    fac_service_o LowCardinality(String),  -- varchar(2): Class of service
    app_arn String,                        -- varchar(12): ARN (Application Reference Number)
    file_prefix String,                    -- char(10): File Prefix
    order_number Nullable(Int32),          -- smallint: Uniquely identifies the position of the row
    last_update_date Nullable(Date32),     -- datetime: The date this record was last updated.
    snapshot_date Date                     -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (main_application_id, facility_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
