-- The sixty-odd surveys, with what each one actually contributed to this load.
--
-- Start here. The dataset's difficulty is that "BLS" is not one thing: `cu` and `cw` are the same
-- index for two populations, `ce` and `ee` are the same payroll survey before and after a
-- redesign, and six separate directories are all called "Occupational Injuries and Illnesses -
-- Characteristics Data" and differ by which year's case-coding manual they use.
--
--     SELECT survey, title, series, observations, first_year, last_year
--     FROM datasets.bls_surveys ORDER BY observations DESC
--
-- The counts are measured from bls_observations and bls_series after the load, not copied from
-- the source, so a survey whose files failed to parse shows up here as a small number rather than
-- as a missing row. The monitor reconciles them against the tables.
ATTACH TABLE datasets.bls_surveys UUID 'e9440274-a943-537e-bd20-3007b34a5792'
(
    survey LowCardinality(String),              -- the directory name under pub/time.series
    title String,                               -- from the survey's own .txt, first line
    series UInt32,
    observations UInt64,
    first_year UInt16,
    last_year UInt16,
    files UInt16,                               -- data files loaded, not files in the directory
    bytes UInt64,                               -- their size at the source
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY survey
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
