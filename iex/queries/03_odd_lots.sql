-- The rise of the odd lot. A trade of fewer than a hundred shares used not to be reported to the
-- consolidated tape at all, and as share prices rose - and as retail brokers started routing
-- single-share orders - they went from a curiosity to most of the trades on the tape.
--
-- Bit 0x20 of the sale condition flags marks an odd lot.
SELECT toYear(date) AS year,
       round(100 * countIf(bitAnd(flags, 32) != 0) / count(), 1) AS pct_of_trades_odd_lot,
       round(100 * sumIf(size, bitAnd(flags, 32) != 0) / sum(size), 2) AS pct_of_shares,
       round(avg(size)) AS mean_trade_size,
       round(median(size)) AS median_trade_size
FROM iex_trades
GROUP BY year
ORDER BY year;
