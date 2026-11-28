-- What each translator rebroadcasts: the primary station and how the signal is delivered. 130,097 rows.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_int_translator UUID 'baa4a9de-d767-5e83-912f-02de57d8dcd8'
(
    application_id Int32,                     -- int, NOT NULL
    delivery_method LowCardinality(String),   -- char(1)
    prim_callsign String,                     -- callsign
    prim_comm_city String,                    -- city
    prim_comm_state LowCardinality(String),   -- state
    prim_sta_out_channel Nullable(Int32),     -- int
    primary_via String,                       -- varchar(13)
    scnd_comm_city String,                    -- city
    scnd_comm_state LowCardinality(String),   -- state
    third_comm_city String,                   -- city
    third_comm_state LowCardinality(String),  -- state
    trans_input_channel Nullable(Int32),      -- int
    prim_facility_id Nullable(Int32),         -- int
    last_change_date Nullable(Date32),        -- datetime
    snapshot_date Date                        -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY application_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
