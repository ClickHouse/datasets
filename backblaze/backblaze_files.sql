-- Which of Backblaze's quarterly archives are loaded, and what each held. A row lands here once the
-- archive's daily files are in, so a load can be stopped between quarters and resumed, and the
-- table says honestly how much of the thirteen years is present.
ATTACH TABLE datasets.backblaze_files UUID '2759da8f-8aa6-5c82-975d-392d7fdbb7a2'
(
    name String,                      -- 'data_Q1_2026.zip'
    period String,                    -- '2026 Q1', or '2013' for the three annual archives
    days UInt16,                      -- daily CSVs the archive contained
    compressed_bytes UInt64,
    rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY name
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 86400;
