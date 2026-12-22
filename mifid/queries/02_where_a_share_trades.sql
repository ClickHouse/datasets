-- One share, SAP, on every venue: how fragmented European trading is.
SELECT date, venue, count() AS trades, sum(quantity) AS shares, min(price) AS low, max(price) AS high
FROM mifid_trades
WHERE isin = 'DE0007164600' AND price_currency = 'EUR' AND NOT has(flags, 'CANC')
GROUP BY date, venue
ORDER BY date, shares DESC;
