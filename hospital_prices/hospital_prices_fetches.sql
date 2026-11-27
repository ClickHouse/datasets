-- Every attempt to download a machine-readable file: one row per URL per run, successful or not.
--
-- This is what says a file is still current. hospital_prices_files has one row per content
-- version and so cannot tell a file published once and never touched from one that disappeared
-- a year ago; here, a URL answering 200 or 304 with the same sha256 in the latest run is a file
-- the hospital still publishes. It is also the record of the part of the data that cannot be
-- reached: 403 from a bot wall, 404 from a link the hospital never fixed, timeouts.
ATTACH TABLE datasets.hospital_prices_fetches UUID '406e4c9c-86d5-5400-bee2-7c58fe7582ff'
(
    run_date Date COMMENT 'The crawl this fetch belongs to',
    fetched_at DateTime,
    url String,
    http_status UInt16 COMMENT '0 when there was no HTTP answer at all',
    error String COMMENT 'curl''s error, or what was wrong with the content',
    bytes UInt64,
    sha256 String COMMENT 'Of the content; empty when nothing was downloaded. A 304 repeats the previous one',
    etag String,
    http_last_modified Nullable(DateTime),
    new_content Bool COMMENT 'The content had not been seen before, and was loaded',
    seconds Float32 COMMENT 'Download time'
)
ENGINE = MergeTree
ORDER BY (url, fetched_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
