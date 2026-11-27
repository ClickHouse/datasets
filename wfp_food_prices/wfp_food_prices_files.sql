-- Which HDX files each build of the WFP tables read.
--
-- HDX publishes the prices as one global CSV per year, plus the market, commodity and currency
-- lists; WFP regenerates them from its database, recent years weekly and older years now and
-- then. The update rebuilds every table whenever any file's last_modified changes, so this holds
-- one row per file per build. The newest build's price rows sum to wfp_food_prices's count.
--
-- Written after the swap. A rebuild replaces the tables rather than appending, so a crash between
-- the two costs a repeated build, never a double count.
ATTACH TABLE datasets.wfp_food_prices_files UUID '9a63c080-e427-535f-be7a-f24d05d2432a'
(
    file String COMMENT 'File name, e.g. wfp_food_prices_global_2024.csv',
    resource_id String COMMENT 'HDX resource id',
    url String,
    last_modified DateTime COMMENT 'HDX''s last_modified for the resource',
    bytes UInt64,
    rows UInt64 COMMENT 'Rows loaded from it',
    loaded_at DateTime COMMENT 'The build; every file of one build shares it'
)
ENGINE = ReplacingMergeTree
ORDER BY (loaded_at, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
