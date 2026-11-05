-- Every trade executed on IEX, from the exchange's own market data feed, nanosecond-stamped.
--
-- Data provided for free by IEX. By accessing or using IEX Historical Data, you agree to the
-- IEX Historical Data Terms of Use (https://www.iex.io/products/market-data-connectivity/hist-terms).
--
-- IEX publishes its complete historical market data as the raw multicast capture - the same
-- packets its members received, not a cleaned-up extract - and permits redistribution with
-- attribution. That combination is rare: NASDAQ ITCH and NYSE TAQ are both commercial products
-- whose free samples exist so that buyers can test a parser. This is the real tape, for a
-- decade, free.
--
--     -- The flash crash of 2020-03-16, minute by minute.
--     SELECT toStartOfMinute(time) AS m, count() AS trades, sum(size) AS shares,
--            round(sum(price * size) / sum(size), 2) AS vwap
--     FROM datasets.iex_trades
--     WHERE symbol = 'SPY' AND date = '2020-03-16'
--     GROUP BY m ORDER BY m
--
-- One venue, not the whole market. IEX executes a low single-digit percentage of US equity
-- volume, so this is a sample of the tape rather than the tape. It is a *representative* sample -
-- IEX trades the same NMS securities as everyone else, under the same rules - but a volume
-- figure from this table is IEX's volume, not the market's. The consolidated tape is SIP data
-- and is not free.
--
-- Prices are decimal, not float. The feed carries them as signed 64-bit integers with four
-- implied decimal places, which is exactly representable; Float64 is not, and a half-cent that
-- does not round-trip is a half-cent that breaks a GROUP BY on price.
ATTACH TABLE datasets.iex_trades UUID '33d4b543-8ab8-5851-8922-54560d9df38f'
(
    -- The trading day, from the file name rather than the timestamp: a handful of messages carry
    -- clocks a few microseconds either side of midnight UTC and would otherwise be filed under
    -- the wrong day.
    date Date,
    -- Nanoseconds since the epoch, UTC, as the matching engine stamped it. US market hours are
    -- 14:30-21:00 UTC in summer and 14:30-21:00 EST shifted an hour in winter, so the regular
    -- session is not at a fixed UTC time - use the exchange calendar, not the clock.
    time DateTime64(9),
    symbol LowCardinality(String),              -- the NMS symbol, space-padding stripped
    size UInt32,                                -- shares
    price Decimal64(4),                         -- dollars, four implied decimals, exact
    -- IEX's own identifier for the execution, unique within a day. Two rows sharing one is the
    -- two halves of a single execution reported separately, which is normal.
    trade_id UInt64,
    -- Sale condition bits, as published. 0x80 intermarket sweep, 0x40 extended hours, 0x20 odd
    -- lot, 0x10 trade through exempt, 0x08 single price cross. A trade outside the regular
    -- session has 0x40 set, which is how to exclude pre- and post-market without guessing times.
    flags UInt8
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- Date first: a query for one day or one range skips the rest through the sparse index, and a
-- day is also the unit this table is loaded in. Symbol next, because within a day almost every
-- question is about one security.
ORDER BY (date, symbol, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
