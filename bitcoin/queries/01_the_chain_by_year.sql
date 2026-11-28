-- Bitcoin year by year: blocks, transactions, how full the blocks were and what users paid.
--
-- The block subsidy halves every 210,000 blocks (50 BTC in 2009, 3.125 BTC since April 2024), so
-- fees are what will be left to pay the miners; their share of the reward is the last column.
-- Everything here comes from the two tables sorted by height, so it reads the columns once.
SELECT
    toYear(b.timestamp) AS year,
    count() AS blocks,
    sum(b.transaction_count) AS transactions,
    round(avg(b.weight) / 4000000 * 100, 1) AS avg_fullness_pct,
    round(any(t.fees_btc)) AS fees_btc,
    round(any(t.fees_btc) / (any(t.fees_btc) + any(t.subsidy_btc)) * 100, 2) AS fee_share_pct
FROM bitcoin_blocks AS b
INNER JOIN (
    SELECT toYear(block_timestamp) AS year,
           sumIf(fee, NOT is_coinbase) / 1e8 AS fees_btc,
           (sumIf(output_value, is_coinbase) - sumIf(fee, NOT is_coinbase)) / 1e8 AS subsidy_btc
    FROM bitcoin_transactions GROUP BY year) AS t ON t.year = toYear(b.timestamp)
GROUP BY year
ORDER BY year;
