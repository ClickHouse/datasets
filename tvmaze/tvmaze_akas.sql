-- Alternate titles of every show: what it is called in other countries and languages.
--
-- country_code is empty for a title TVmaze does not tie to a country (an earlier working title,
-- a common abbreviation).
ATTACH TABLE datasets.tvmaze_akas UUID 'ae0e8c95-0e98-5e23-a642-c809837983bb'
(
    show_id UInt32,
    name String,
    country_code LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2, empty when not tied to a country',
    country_name LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (show_id, country_code)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
