-- Ether deposited into the beacon chain deposit contract each month, by any route. A staker can
-- call the contract directly, but most deposits go through other contracts - liquid staking
-- pools, batch depositors - which a transactions table does not see; the traces do. 32 ETH per
-- validator, until the Pectra upgrade of 2025 allowed larger ones.
--
-- ethereum_traces is sorted by callee, so one contract's incoming calls are a single range.
SELECT
    toStartOfMonth(block_timestamp) AS month,
    count() AS deposits,
    round(sum(value) / 1e18) AS eth,
    uniqExact(from_address) AS callers,
    countIf(trace_address = '') AS direct
FROM ethereum_traces
WHERE to_address = '0x00000000219ab540356cbb839cbe05303d7705fa'
  AND trace_type = 'call' AND value > 0 AND status = 1
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'eth';
