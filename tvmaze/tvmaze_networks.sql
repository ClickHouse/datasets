-- Broadcast networks and web channels (streaming services) that shows and seasons air on.
--
-- TVmaze keeps the two in separate id spaces, so the key is (kind, id): network 1 and web
-- channel 1 are different things. Collected from the objects embedded in shows and seasons; a
-- network no show is on is not here.
ATTACH TABLE datasets.tvmaze_networks UUID '5e92983d-f5b2-50b1-8f8e-9147a3c977b2'
(
    kind LowCardinality(String) COMMENT 'network or web_channel',
    id UInt32,
    name String,
    country_code LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2; empty for a global web channel',
    country_name LowCardinality(String),
    timezone LowCardinality(String) COMMENT 'The country''s time zone, in which schedule times are given',
    official_site String,
    shows UInt32 COMMENT 'Shows in tvmaze_shows that name it'
)
ENGINE = MergeTree
ORDER BY (kind, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
