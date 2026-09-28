-- One OTC stock through one day, at the resolution the intraday feed actually has. Note that
-- `volume` is the running total for the day rather than the size of each trade, so it only ever
-- climbs - the size of a trade is the difference between consecutive rows.
SELECT
    time,
    price,
    volume AS cumulative_volume,
    volume - any(volume) OVER (ORDER BY time ROWS BETWEEN 1 PRECEDING AND 1 PRECEDING) AS traded,
    ask,
    bid
FROM stocks_intraday
WHERE symbol = 'AABVF' AND toDate(time) = '2011-01-03'
ORDER BY time;
