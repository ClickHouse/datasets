-- Intraday quotes for OTC-BB and Pink Sheet stocks, 2008 to 2011, from Yahoo's market feed. One row
-- is one quote: a price, the day's running volume, and the best ask and bid at that moment.
--
-- `time` is US Eastern, which is not something the source states - it is what the data says. Quotes
-- start at nine, peak at three and stop at four, which is the New York session and no other.
ATTACH TABLE datasets.stocks_intraday UUID 'af0b2373-f289-5368-9e43-d17d9195f956'
(
    symbol LowCardinality(String),
    time DateTime('America/New_York'),
    -- Decimal64 where the daily table needs only Decimal32: one 2010 quote of MTRAF is priced at
    -- 1,000,000.000, which is a digit past what Decimal32(3) holds. Nothing else here comes close -
    -- the next highest is 183,000 - and no daily price passes 9,963.24.
    price Decimal64(3),
    volume UInt32,                    -- cumulative for the day so far, not the size of this trade
    ask Decimal64(3),                 -- zero where the feed carried no quote, which is most rows
    ask_size UInt32,
    bid Decimal64(3),
    bid_size UInt32
)
ENGINE = MergeTree
ORDER BY (symbol, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
