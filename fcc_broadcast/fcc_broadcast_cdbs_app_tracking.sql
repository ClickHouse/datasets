-- The processing history of each application: status (granted, dismissed, ...), status date, cut-off
-- and construction-permit expiry dates. 981,090 rows, one per application.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_app_tracking UUID 'f930097b-4f76-5082-9736-5b10a6975868'
(
    application_id Int32,                     -- int, NOT NULL: A system-generated incremental number uniquely identifying each application
    app_status_date Nullable(Date32),         -- datetime: Date the application status took effect.
    cutoff_date Nullable(Date32),             -- datetime: The cutoff date of the application. FA/TA: window close date for applications to file for the allotment (its actually populated in...
    cutoff_type LowCardinality(String),       -- char(1): A code for the type of cutoff
    cp_exp_date Nullable(Date32),             -- datetime: The date the Construction Permit will expire
    app_status LowCardinality(String),        -- varchar(5): Specifying the current application status
    dtv_checklist LowCardinality(String),     -- varchar(1): DTV Checklist application values Y, N
    amendment_stamped_date Nullable(Date32),  -- datetime: The official stamped date of an amendment.
    accepted_date Nullable(Date32),           -- datetime: The date the application is accepted for filing by the FCC. Generally feeable applications are not accepted until the fee is paid. This...
    tolling_code LowCardinality(String),      -- char(1): Code indicating the reason for changing the CP expiration date: J-Judicial Review, A-Administrative Review, G-Act of God, C-Failure of...
    last_change_date Nullable(Date32),        -- datetime: The date this record was last updated.
    snapshot_date Date                        -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY application_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
