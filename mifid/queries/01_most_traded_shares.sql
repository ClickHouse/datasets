-- The most traded instruments in euros, over every venue, on the last full day.
SELECT isin, count() AS trades, uniqExact(venue) AS venues,
       round(sum(toFloat64(price) * toFloat64(quantity)) / 1e6, 1) AS million_eur,
       round(sum(toFloat64(price) * toFloat64(quantity)) / sum(toFloat64(quantity)), 3) AS vwap
FROM mifid_trades
WHERE date = (SELECT max(date) FROM mifid_trades WHERE feed = 'DETR')
  AND price_currency = 'EUR' AND price_notation = 'MONE' AND quantity > 0 AND NOT has(flags, 'CANC')
  AND feed NOT IN ('DEUR', 'DEEX', 'DPOW')
GROUP BY isin
ORDER BY million_eur DESC
LIMIT 1000;
