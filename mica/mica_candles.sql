-- One-minute prices of every market on Bitstamp, a crypto exchange authorised under the EU's MiCA
-- regulation, from the first trade in August 2011.
--
-- Minutes without trades are not stored. The source fills them in with the previous close and a
-- volume of zero.
ATTACH TABLE datasets.mica_candles UUID '94e49b5d-a056-5b90-bb60-0221ea52cfd9'
(
    venue LowCardinality(String) COMMENT 'The exchange: bitstamp',
    market LowCardinality(String) COMMENT 'As the exchange spells it, e.g. btceur. See mica_markets',
    time DateTime('UTC') COMMENT 'Start of the minute',
    open Decimal(38, 18) COMMENT 'In the counter currency',
    high Decimal(38, 18),
    low Decimal(38, 18),
    close Decimal(38, 18),
    volume Decimal(38, 18) COMMENT 'In the base currency'
)
ENGINE = ReplacingMergeTree
ORDER BY (venue, market, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600
COMMENT 'One-minute prices on crypto exchanges authorised under MiCA. Source: Bitstamp.';
