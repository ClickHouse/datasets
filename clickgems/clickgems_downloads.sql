-- Every download of a gem from RubyGems.org since 2017-06-05, one row per request for a .gem file:
-- `gem install rails`, a `bundle install` in CI, a mirror syncing - anything that fetched a gem
-- through RubyGems.org's Fastly CDN. ClickGems' `rubygems.downloads`, copied in full and cleaned of
-- the log files its ingestion loaded more than once (see clickgems_downloads_replays and
-- README.md).
--
-- One row per CDN log line. The client IP is not in it: client_* is Fastly's geolocation of it
-- (city-level coordinates to three decimals, the UTC offset of its time zone as +-hhmm, the
-- connection type). user_agent is the RubyGems/Bundler user agent taken apart - which tool, its
-- version, the Ruby and RubyGems versions, the CI it says it runs in, and the platform it builds
-- for. gem, version and platform are parsed from request_path
-- (/gems/<gem>-<version>[-<platform>].gem).
--
-- Almost every row is a 200 for a GET; about 0.15% are 304s and a few are HEADs. They are kept, and
-- the aggregates count them, as ClickGems' do.
--
-- Ordered by gem and then time, so one gem's history is a contiguous range. A day across all gems
-- is not: for that, the clickgems_downloads_per_day* tables are far cheaper.
ATTACH TABLE datasets.clickgems_downloads UUID 'f3975906-89ae-512d-a104-743634d4575f'
(
    timestamp DateTime,
    gem String,
    version String,
    platform LowCardinality(String),
    request_path String,
    request_query String,
    user_agent Tuple(
        agent_name LowCardinality(String),
        agent_version LowCardinality(String),
        bundler LowCardinality(String),
        ci LowCardinality(String),
        command LowCardinality(String),
        jruby LowCardinality(String),
        options LowCardinality(String),
        platform Tuple(cpu LowCardinality(String), os LowCardinality(String), version LowCardinality(String)),
        ruby LowCardinality(String),
        rubygems LowCardinality(String),
        truffleruby LowCardinality(String)),
    tls_cipher LowCardinality(String),
    time_elapsed Int64,
    client_continent LowCardinality(String),
    client_country LowCardinality(String),
    client_region LowCardinality(String),
    client_city LowCardinality(String),
    client_latitude Float64,
    client_longitude Float64,
    client_timezone LowCardinality(String),
    client_connection LowCardinality(String),
    request LowCardinality(String),
    request_host LowCardinality(String),
    request_bytes Int64,
    http2 Bool,
    tls Bool,
    tls_version LowCardinality(String),
    response_status Int16,
    response_text LowCardinality(String),
    response_bytes Int64,
    response_cache LowCardinality(String),
    cache_state LowCardinality(String),
    cache_lastuse Float64,
    cache_hits Int64,
    server_region LowCardinality(String),
    server_datacenter LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (gem, timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
