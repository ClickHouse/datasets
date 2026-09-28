-- Interday prices for 7,084 US symbols, 1970 to 2006, as Andy Pavlo collected them from the open web
-- in 2007. One row is one symbol's trading day. These are the prices as they were quoted at the time,
-- not adjusted for splits or mergers - which is unusual, and the reason the set is worth keeping: a
-- split-adjusted history rewrites the past every time a company splits, and this one does not.
ATTACH TABLE datasets.stocks_daily UUID '643948ff-0da0-551d-a7b8-2d53d9fc1e91'
(
    symbol LowCardinality(String),
    date Date,
    price Decimal32(3),               -- the close; thousandths of a dollar, as published
    volume UInt32,
    open Decimal32(3),
    low Decimal32(3),
    high Decimal32(3)
)
ENGINE = MergeTree
-- Symbol first: every question anyone asks of this table starts by naming a company.
ORDER BY (symbol, date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
