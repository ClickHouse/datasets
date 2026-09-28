-- The 7,084 symbols that have a price history here, and what company each one was. Andy Pavlo's
-- research was on penny stocks, so this reaches well past the major markets.
ATTACH TABLE datasets.stocks_symbols UUID '26ae9e4b-5028-51c0-8fc7-35725721c4a4'
(
    symbol String,
    name String                       -- empty for five symbols the source never named
)
ENGINE = MergeTree
ORDER BY symbol
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
