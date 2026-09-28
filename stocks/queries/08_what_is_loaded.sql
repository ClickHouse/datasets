-- The shape of the whole dataset, and the check that the intraday half is complete: the source
-- publishes a quote count per symbol per year, and it agrees with the loaded rows exactly.
SELECT * FROM (
    SELECT 'daily prices' AS part, count() AS rows, toString(min(date)) AS first, toString(max(date)) AS last FROM stocks_daily
    UNION ALL
    SELECT 'intraday quotes', count(), toString(toDate(min(time))), toString(toDate(max(time))) FROM stocks_intraday
    UNION ALL
    SELECT 'intraday quotes the source promised', sum(quotes), '', '' FROM stocks_intraday_symbols
    UNION ALL
    SELECT 'symbols with a history', count(), '', '' FROM stocks_symbols
    UNION ALL
    SELECT 'market listings', count(), '', '' FROM stocks_listings
)
ORDER BY rows DESC;
