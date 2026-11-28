-- Every call sign each facility has had, in order: 147,764 rows. callsign_seq_id 1 is the oldest one
-- recorded and the highest is the call held in January 2024; begin_date is often missing for the oldest.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_call_sign_history UUID '755e2733-048d-505a-9664-841ae4a8ef74'
(
    begin_date Nullable(Date32),        -- datetime: The date the facility's use of a call sign became effective.
    callsign String,                    -- callsign: A call sign assigned to the facility (may be current call sign or previous).
    callsign_hist_id Nullable(Int32),   -- int: Uniquely identifies a call sign history record
    callsign_seq_id Int32,              -- tinyint, NOT NULL: Uniquely identifies the sequence of a call sign history record for a particular facility ID
    facility_id Int32,                  -- int, NOT NULL: Uniquely identifies a facility
    last_change_date Nullable(Date32),  -- datetime
    snapshot_date Date                  -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (facility_id, callsign_seq_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
