-- The five market lists as one answer per symbol. A symbol on more than one list is normal - the
-- OTC-BB and Pink Sheets overlap heavily - and a symbol on none of them simply stopped trading
-- before January 2008, when the lists were taken.
SELECT
    markets,
    count() AS symbols,
    round(100 * count() / sum(count()) OVER (), 1) AS pct
FROM (
    SELECT symbol, arraySort(groupArray(market)) AS markets
    FROM stocks_listings
    GROUP BY symbol
)
GROUP BY markets
ORDER BY symbols DESC;
