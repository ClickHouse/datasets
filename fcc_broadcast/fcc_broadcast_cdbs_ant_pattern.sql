-- The relative field of each directional FM/TV antenna by azimuth: 2,180,650 rows.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_ant_pattern UUID '615c671e-99ac-5ff2-aa2c-fb5e498caff4'
(
    antenna_id Int32,                   -- int, NOT NULL: Identifies a specific antenna make and model
    azimuth Nullable(Float64),          -- float(), NOT NULL: Azimuth, in whole degrees, on which the relative field is measured.
    field_value Nullable(Float64),      -- float(), NOT NULL: The relative field value for a specific azimuth
    additional_az_num Nullable(Int32),  -- smallint: Identifies Order Additional Azimuths Entered from the Form
    last_change_date Nullable(Date32),  -- datetime
    snapshot_date Date                  -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY antenna_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
