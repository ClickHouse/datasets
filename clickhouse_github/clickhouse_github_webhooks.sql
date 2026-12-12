-- Every webhook delivery GitHub sent for the public ClickHouse repositories, byte for byte:
-- the event, the action, and the payload as received by the Cloudflare Worker (worker/). This is
-- the raw log; clickhouse_github_events has the deliveries the API cannot reproduce, as rows.
-- Deliveries for private repositories are dropped by the Worker and never stored.
ATTACH TABLE datasets.clickhouse_github_webhooks UUID '3d0e52d2-5bb4-5891-a5d0-3789f5be2b2e'
(
    delivery_id String COMMENT 'X-GitHub-Delivery',
    event LowCardinality(String) COMMENT 'X-GitHub-Event',
    action LowCardinality(String),
    received_at DateTime64(3, 'UTC'),
    repo LowCardinality(String),
    number UInt32,
    sender LowCardinality(String),
    hook_id UInt64,
    installation_id UInt64,
    payload String CODEC(ZSTD(6)) COMMENT 'the JSON body as sent'
)
ENGINE = ReplacingMergeTree
PARTITION BY toYYYYMM(received_at)
ORDER BY (event, received_at, delivery_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
