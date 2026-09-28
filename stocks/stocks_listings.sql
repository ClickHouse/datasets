-- Which US market each symbol was listed on, as of January 2008 - the five lists published alongside
-- the price history. A symbol can appear on more than one, and plenty of symbols in `stocks_daily`
-- appear on none of them: they had stopped trading before the lists were taken.
ATTACH TABLE datasets.stocks_listings UUID 'dafc237e-fbcd-534f-8aeb-e673937c56dc'
(
    market LowCardinality(String),    -- 'nyse', 'amex', 'nasdaq', 'otcbb', 'pinksheets'
    symbol String,
    name String
)
ENGINE = MergeTree
ORDER BY (market, symbol)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
