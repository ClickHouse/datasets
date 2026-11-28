-- Every application CDBS recorded: 1,124,480 of them, back to the 1980s - construction permits, licences,
-- renewals, assignments, transfers. Joined to everything else on application_id.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_application UUID 'e38268d3-ba1c-5eef-b7a7-3891e93d4ad1'
(
    app_arn String,                              -- arn: The ARN of an application. The date application filed (with a 4-digit year) followed by a 3-letter combination representing the order of...
    app_service LowCardinality(String),          -- char(2), NOT NULL
    application_id Int32,                        -- int, NOT NULL: A system-generated incremental number uniquely identifying each application
    facility_id Int32,                           -- int, NOT NULL: Uniquely identifies a facility
    file_prefix String,                          -- file_prefix: Derived combination data type consisting of a "B", the code of the application type (CP=Construction Permit e.g.) and the code for the...
    comm_city String,                            -- city: The city of the facility's "community served"
    comm_state LowCardinality(String),           -- state: The state of the facility's "community served"
    fac_frequency Nullable(Float64),             -- float(): The frequency assigned to the station
    station_channel Nullable(Int32),             -- int: Channel number
    fac_callsign String,                         -- callsign: The call sign of the facility/station
    general_app_service LowCardinality(String),  -- varchar(2): Whether application service is AM, FM, TV, or DT. Tied directly to a form question. Needed for some forms because the real app_service...
    app_type LowCardinality(String),             -- varchar(4): The type of application being processed. Code-driven and popul
    paper_filed_ind LowCardinality(String),      -- char(1): Indicates whether a form has been paper filed
    dtv_type LowCardinality(String),             -- varchar(8): Indicates whether the facility will operate as a pre-transition facility, post- transition facility or both
    frn String,                                  -- varchar(10)
    shortform_app_arn String,                    -- varchar(12)
    shortform_file_prefix String,                -- varchar(10)
    corresp_ind LowCardinality(String),          -- char(1)
    assoc_facility_id Nullable(Int32),           -- int: The associated analog facility of a digital low power companion channel station
    network_affil String,                        -- varchar(100)
    sat_tv_ind LowCardinality(String),           -- char(1)
    comm_county String,                          -- char(20)
    comm_zip1 LowCardinality(String),            -- char(5)
    comm_zip2 LowCardinality(String),            -- char(4)
    app_code String,                             -- varchar(10)
    last_change_date Nullable(Date32),           -- datetime
    snapshot_date Date                           -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (facility_id, application_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
