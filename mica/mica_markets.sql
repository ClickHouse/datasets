-- The markets of the exchanges in mica_trades and mica_candles, as they are today.
ATTACH TABLE datasets.mica_markets UUID '11c85fb1-061e-52a0-9a82-c05046942403'
(
    venue LowCardinality(String),
    market LowCardinality(String) COMMENT 'The name used in mica_trades and mica_candles',
    name String COMMENT 'E.g. BTC/EUR',
    base_currency LowCardinality(String),
    counter_currency LowCardinality(String),
    market_type LowCardinality(String) COMMENT 'SPOT or PERPETUAL. Perpetuals are derivatives, which MiFID II covers and MiCA does not',
    trading LowCardinality(String) COMMENT 'Enabled or Disabled',
    description String,
    updated DateTime('UTC')
)
ENGINE = ReplacingMergeTree(updated)
ORDER BY (venue, market)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600
COMMENT 'Markets of the crypto exchanges in mica_trades and mica_candles. Source: Bitstamp.';
