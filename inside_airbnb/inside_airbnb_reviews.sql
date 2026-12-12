-- Every guest review Inside Airbnb has collected: one row per review, however many snapshots
-- repeated it.
--
-- A snapshot's reviews file is cumulative - every review the listing has ever had - so Ireland's
-- 2.2 million reviews arrive again with each quarterly snapshot. Loading them all as rows would
-- multiply the table by the number of snapshots for nothing, so this is a ReplacingMergeTree on
-- (listing_id, id) that keeps the copy from the newest snapshot. Query it with FINAL, or with a
-- GROUP BY on the key, for exact counts.
--
-- The key is the pair, not the review id alone: the same review id is attached to up to twelve
-- listings in one file (Amsterdam, 2026-09-16: 6,552 such ids), which is how Airbnb shows a
-- multi-listing host's reviews. A review that vanished from Airbnb stays here, from the last
-- snapshot that had it.
--
--     SELECT toYear(date) AS year, count() FROM datasets.inside_airbnb_reviews FINAL
--     WHERE area = 'the-netherlands/north-holland/amsterdam' GROUP BY year ORDER BY year
--
-- `comments` is the guest's own text, HTML line breaks (`<br/>`) included, in whatever language
-- they wrote. Inside Airbnb, http://insideairbnb.com, CC BY 4.0.
ATTACH TABLE datasets.inside_airbnb_reviews UUID '66bb8fbe-cda0-50f0-b5d7-936170cc9a7b'
(
    listing_id UInt64,
    id UInt64 COMMENT 'Airbnb review id',
    date Date,
    reviewer_id UInt64,
    reviewer_name String,
    comments String CODEC(ZSTD(3)),
    area LowCardinality(String) COMMENT 'Path on data.insideairbnb.com of the newest snapshot that had it',
    country LowCardinality(String),
    region LowCardinality(String),
    city LowCardinality(String),
    snapshot_date Date COMMENT 'The newest snapshot that had it'
)
ENGINE = ReplacingMergeTree(snapshot_date)
ORDER BY (listing_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
