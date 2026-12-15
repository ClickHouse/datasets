-- Downloads per gem, version, day, gem platform and country.
--
-- country_code is ISO 3166-1 alpha-2, from Fastly's country name through clickgems_countries as
-- ClickGems maps it; a name it does not know gives ''. client_country is Fastly's name, kept beside
-- it and in the key.
--
-- Built here from clickgems_downloads, unit by unit as the raw rows arrive, so it always agrees
-- with clickgems_downloads exactly. A SummingMergeTree: rows with the same key may not have been
-- merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_per_day_by_version_by_platform_by_country UUID '5fc565e0-77dc-5fef-9761-d3ecc9b7bf33'
(
    date Date,
    gem String,
    version String,
    platform LowCardinality(String),
    country_code LowCardinality(String),
    client_country LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem, version, date, platform, country_code, client_country)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
