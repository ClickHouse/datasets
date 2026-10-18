-- The caveats attached to individual numbers.
--
-- The World Bank ships three note files beside the data, at three different grains, and they are
-- the difference between a value and a value you can defend:
--
--   observation    (country, indicator, year) - 850,834 rows. "Data are classified as official
--                  aid.", "Estimate.", "Based on the 2011 census." This is the one that matters:
--                  it is where a value admits to being provisional, modelled, or on a different
--                  basis from its neighbours.
--   country_series (country, indicator)       - 7,945 rows. Where a country's numbers for a
--                  series come from, which is often a different agency than the headline source.
--   series_time    (indicator, year)          - 143 rows. Notes that apply to a whole year of an
--                  indicator across every country.
--
-- One table rather than three, because three tables of 143, 7,945 and 850,834 rows with the same
-- two text columns is filing rather than modelling. `scope` says which grain a row is at, and the
-- key columns that do not apply to that grain are empty - country_code is empty for series_time,
-- year is 0 for country_series. The monitor asserts each scope has exactly the keys it should.
--
--     -- Is this number an estimate?
--     SELECT note FROM datasets.world_bank_wdi_notes
--     WHERE scope = 'observation' AND country_code = 'SSD'
--       AND indicator_code = 'SP.POP.TOTL' AND year = 2022
--
-- A missing note means nothing was said, which is the normal case: 850,834 notes against nine
-- million observations.
ATTACH TABLE datasets.world_bank_wdi_notes UUID '24f3d8a3-a8aa-510f-b08c-b24a29bfe79c'
(
    -- 'observation', 'country_series' or 'series_time'. Which of the three source files the row
    -- came from, and therefore which of the key columns below are meaningful.
    scope LowCardinality(String),
    indicator_code LowCardinality(String),      -- set for all three scopes
    country_code LowCardinality(String),        -- empty for series_time
    year UInt16,                                -- 0 for country_series
    note String
)
ENGINE = MergeTree
-- No PARTITION BY. 859,000 rows.
-- Same leading column as world_bank_wdi, so a note is looked up the way the observation it
-- annotates was found.
ORDER BY (scope, indicator_code, country_code, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
