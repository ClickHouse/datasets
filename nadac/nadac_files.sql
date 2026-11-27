-- Which of data.medicaid.gov's yearly NADAC datasets the table was built from, and when.
--
-- CMS publishes NADAC as one dataset per calendar year. Past years are frozen; the current year's
-- file is re-issued every week under a new URL with the new week appended. The update asks the
-- catalogue each day and rebuilds the whole table when any year's `modified` has changed, so this
-- holds one row per year per build, and the newest build's rows sum to the table's count.
--
-- Written after the swap. A rebuild replaces the table rather than appending to it, so a crash
-- between the two costs one repeated build, never a double count.
ATTACH TABLE datasets.nadac_files UUID '13436b6b-8cc3-53f0-8a92-3ab492cbf3c9'
(
    year UInt16,
    dataset_id String COMMENT 'data.medicaid.gov dataset identifier',
    url String,
    modified DateTime COMMENT 'The catalogue''s modified time for the dataset',
    bytes UInt64,
    rows UInt64 COMMENT 'Rows loaded from this year''s file',
    loaded_at DateTime COMMENT 'The build; every year of one build shares it'
)
ENGINE = ReplacingMergeTree
ORDER BY (loaded_at, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
