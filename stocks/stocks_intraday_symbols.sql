-- The companies quoted in each year of `stocks_intraday`, with the number of quotes the source says
-- it has for each. That count is exact - it agrees with the loaded rows symbol for symbol - which
-- makes this table the check on whether the intraday load is complete, and it is what the monitor
-- checks. The totals printed on the source's own page do not agree with it for 2011.
ATTACH TABLE datasets.stocks_intraday_symbols UUID '85015f82-dea3-5090-b95e-621a18473288'
(
    year UInt16,
    symbol String,
    name String,
    quotes UInt32,                    -- how many rows this symbol has in stocks_intraday that year
    first_seen DateTime('America/New_York'),
    last_seen DateTime('America/New_York')
)
ENGINE = MergeTree
ORDER BY (year, symbol)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
