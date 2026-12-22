-- The last day on the exchange, market by market.
SELECT market, any(counter_currency) AS currency, count() AS trades, sum(price * toFloat64(amount)) AS turnover,
       argMax(price, trade_id) AS last_price
FROM mica_trades AS t FINAL
INNER JOIN (SELECT market, counter_currency FROM mica_markets FINAL) AS m USING (market)
WHERE time >= (SELECT max(time) FROM mica_trades) - INTERVAL 1 DAY
GROUP BY market
ORDER BY trades DESC;
