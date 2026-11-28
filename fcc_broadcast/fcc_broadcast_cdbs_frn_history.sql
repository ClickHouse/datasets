-- Which FCC Registration Number held each facility, and from when: 139,580 rows. An FRN is an opaque
-- per-entity id, so a change of FRN is a change of licensee, without a name.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_frn_history UUID '6bdb14a5-6103-54bc-adf9-382c4c2d8812'
(
    frn_history_id Int32,              -- int, NOT NULL
    facility_id Int32,                 -- int, NOT NULL
    frn String,                        -- varchar(10), NOT NULL
    application_id Nullable(Int32),    -- int
    date_inserted Nullable(Date32),    -- datetime
    valid_ind LowCardinality(String),  -- char(1)
    snapshot_date Date                 -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (facility_id, frn_history_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
