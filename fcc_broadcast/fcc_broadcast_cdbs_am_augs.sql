-- Augmentations of AM directional patterns: 60,567 rows, each widening the theoretical pattern over a
-- span of azimuths.
--
-- From the FCC's CDBS, frozen: the last bundle is of 2024-01-10, after broadcast filings moved to
-- LMS. Column names, order and documented types are the FCC's own (the 11/7/2014 readme; the
-- end-of-line comments quote the Engineering Data Description). Values are as published, trimmed.
ATTACH TABLE datasets.fcc_broadcast_cdbs_am_augs UUID '230edd4c-00f8-5772-802a-9b108afbcac6'
(
    ant_sys_id Int32,                   -- int, NOT NULL: Identifies a specific antenna within a facility.
    aug_id Int32,                       -- tinyint, NOT NULL: Uniquely identifies a specific augmentation; maximum value = 28 azimuth_deg Central azimuth of the augmentation in degrees. Ref 73.152.
    azimuth_deg Nullable(Float64),      -- float()
    radiation_aug Nullable(Float64),    -- float(): The radiation at the central azimuth of the augmentation, in mV/m at 1 km. Ref 73.152.
    span_deg Nullable(Float64),         -- float(): Complete span of the augmentation in degrees. Ref 73.152.
    last_change_date Nullable(Date32),  -- datetime: The date this record was last updated.
    snapshot_date Date                  -- the date of the CDBS bundle this row came from
)
ENGINE = MergeTree
ORDER BY (ant_sys_id, aug_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
