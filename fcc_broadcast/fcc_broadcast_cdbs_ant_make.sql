-- Directional FM/TV antennas by make and model: 112,990 rows, keyed on antenna_id.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_ant_make UUID '50d9d1f4-78a3-56d9-b9ae-73afaac884f0'
(
    antenna_id Int32,                     -- int, NOT NULL: Identifies a specific antenna make and model
    ant_make LowCardinality(String),      -- char(3), NOT NULL: The make of an antenna
    ant_model_num String,                 -- char(60), NOT NULL: The model number of an antenna
    app_service LowCardinality(String),   -- char(2), NOT NULL: The Service using this antenna
    standard_ind LowCardinality(String),  -- char(1): Indicates if Standard pattern is used or the pattern is modified.
    last_change_date Nullable(Date32),    -- datetime: The date this record was last updated.
    snapshot_date Date                    -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY antenna_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
