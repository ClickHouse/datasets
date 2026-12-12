-- Every Airbnb listing in every Inside Airbnb snapshot: what it was, where, who hosted it and what
-- it asked per night on the day it was collected.
--
-- One row per listing per snapshot, so a listing collected every quarter for eight years has some
-- thirty rows, and the history of a city's short-let market is a GROUP BY snapshot_date:
--
--     SELECT snapshot_date, count() AS listings, countIf(room_type = 'Entire home/apt') AS entire,
--            median(price) AS median_price
--     FROM datasets.inside_airbnb_listings WHERE area = 'the-netherlands/north-holland/amsterdam'
--     GROUP BY snapshot_date ORDER BY snapshot_date
--
-- Inside Airbnb's column set has changed many times - 95 columns in 2017, 106 in 2020, 75 in 2023,
-- 96 in 2026 - so the columns here are the ones that have lasted, parsed into types, and `record`
-- holds the whole source row as a JSON object keyed by the file's own header. A column the file
-- did not have is NULL (or empty), never a default dressed up as a value; anything not promoted
-- is one JSONExtractString(record, '<name>') away.
--
-- Traps: `price` is in local currency although the file always writes `$`, and it is NULL for a
-- growing share of listings in recent snapshots (Amsterdam 2026-09-16: 43%). `review_scores_rating` was out of 100 until
-- 2021 and out of 5 since. `area` is the path on data.insideairbnb.com; `ireland` contains
-- `ireland/leinster/dublin`.
--
-- Inside Airbnb, http://insideairbnb.com, CC BY 4.0.
ATTACH TABLE datasets.inside_airbnb_listings UUID 'fe1f7de3-c0a8-5a01-a480-b2fd1b961f7b'
(
    area LowCardinality(String) COMMENT 'Path on data.insideairbnb.com, e.g. united-states/ny/albany',
    country LowCardinality(String) COMMENT 'First path component (slug)',
    region LowCardinality(String) COMMENT 'Second path component, empty for a country-wide area',
    city LowCardinality(String) COMMENT 'Third path component, empty for a country-wide area',
    snapshot_date Date COMMENT 'The snapshot, from the path',
    id UInt64 COMMENT 'Airbnb listing id',
    scrape_id UInt64,
    last_scraped Nullable(Date),
    name String,
    host_id UInt64,
    host_name String,
    host_since Nullable(Date),
    host_is_superhost Nullable(Bool),
    host_listings_count Nullable(UInt32),
    calculated_host_listings_count Nullable(UInt32) COMMENT 'Listings this host has in this area and snapshot',
    neighbourhood_cleansed LowCardinality(String),
    neighbourhood_group_cleansed LowCardinality(String),
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    property_type LowCardinality(String),
    room_type LowCardinality(String),
    accommodates Nullable(UInt16),
    bathrooms Nullable(Float32),
    bathrooms_text LowCardinality(String),
    bedrooms Nullable(Float32),
    beds Nullable(Float32),
    price Nullable(Decimal(12, 2)) COMMENT 'Nightly price in local currency, as collected',
    minimum_nights Nullable(UInt32),
    maximum_nights Nullable(UInt32),
    availability_30 Nullable(UInt16),
    availability_365 Nullable(UInt16),
    number_of_reviews Nullable(UInt32),
    first_review Nullable(Date),
    last_review Nullable(Date),
    review_scores_rating Nullable(Float32) COMMENT 'Out of 100 until 2021, out of 5 since',
    reviews_per_month Nullable(Float32),
    instant_bookable Nullable(Bool),
    license String,
    record String CODEC(ZSTD(3)) COMMENT 'The whole source row as a JSON object, keyed by the file''s header'
)
ENGINE = MergeTree
ORDER BY (area, id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
