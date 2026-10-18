-- The day's structure: what was listed, what was halted, what was auctioned, and when.
--
-- Data provided for free by IEX. By accessing or using IEX Historical Data, you agree to the
-- IEX Historical Data Terms of Use.
--
-- Everything in the TOPS feed that is not a quote or a trade. Small - a few tens of thousands of
-- messages a day against millions of trades - and necessary: a trade at 09:30:00 means something
-- different depending on whether the symbol was in an opening auction, halted, or subject to a
-- short sale price test at the time.
--
--     -- Every trading halt in March 2020, the month the market-wide circuit breakers fired.
--     SELECT date, symbol, time, payload FROM datasets.iex_events
--     WHERE kind = 'trading_status' AND date BETWEEN '2020-03-01' AND '2020-03-31'
--     ORDER BY time LIMIT 50
--
-- THE PAYLOAD IS KEPT AS HEX, DELIBERATELY. IEX has added message types over the years and will
-- add more; a loader that decoded only the ones it knew would silently drop the rest. `kind` is
-- decoded from the leading byte and `payload` is the whole message as published, so a type this
-- parser has not learned is still in the table, in full, waiting for someone to decode it.
-- `unknown` in `kind` means exactly that and is worth a look.
ATTACH TABLE datasets.iex_events UUID '286ff02a-57ea-5631-a34f-350ab07d5f06'
(
    date Date,
    time DateTime64(9),                         -- UTC; zero where the message carries no clock
    symbol LowCardinality(String),              -- empty for messages about the whole session
    -- system_event, security_directory, trading_status, operational_halt,
    -- short_sale_price_test, security_event, official_price, trade_break,
    -- auction_information, retail_liquidity_indicator, or 'unknown'.
    kind LowCardinality(String),
    payload String                              -- the message exactly as published, hex encoded
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (date, kind, symbol, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
