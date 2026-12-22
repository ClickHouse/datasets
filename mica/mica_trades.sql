-- Every trade on Bitstamp, a crypto exchange authorised under the EU's MiCA regulation, since the
-- collector was started. Prices before that are in mica_candles.
ATTACH TABLE datasets.mica_trades UUID '30c8edda-6bb8-5bd2-8666-721f0ee33eb5'
(
    venue LowCardinality(String) COMMENT 'The exchange: bitstamp',
    market LowCardinality(String) COMMENT 'As the exchange spells it, e.g. btceur. See mica_markets',
    time DateTime('UTC') COMMENT 'When the trade was executed; the source gives whole seconds',
    trade_id UInt64 COMMENT 'Assigned by the exchange, increasing',
    price Decimal(38, 18) COMMENT 'In the counter currency',
    amount Decimal(38, 18) COMMENT 'In the base currency',
    side Enum8('buy' = 0, 'sell' = 1) COMMENT 'What the taker did'
)
ENGINE = ReplacingMergeTree
ORDER BY (venue, market, time, trade_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600
COMMENT 'Trades on crypto exchanges authorised under MiCA. Source: Bitstamp.';
