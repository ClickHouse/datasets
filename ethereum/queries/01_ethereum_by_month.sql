-- Ethereum month by month from the block headers alone: blocks, transactions, gas, and the ether
-- burned by the EIP-1559 base fee since London (August 2021). One small table, read once.
--
-- Burned = base fee x gas used, per block; it is exact here, both columns being integers. Since
-- the Merge (September 2022) blocks come every 12 seconds, 7,200 a day.
SELECT
    toStartOfMonth(timestamp) AS month,
    count() AS blocks,
    sum(transaction_count) AS transactions,
    round(avg(gas_used) / 1e6, 2) AS avg_mgas_per_block,
    round(avg(base_fee_per_gas) / 1e9, 2) AS avg_base_fee_gwei,
    round(sum(toUInt128(ifNull(base_fee_per_gas, 0)) * gas_used) / 1e18) AS eth_burned
FROM ethereum_blocks
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'transactions';
