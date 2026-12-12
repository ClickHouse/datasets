-- Contracts deployed per month, and how many of them were exact copies of code deployed before:
-- factories and wallets stamp out the same bytecode by the million. Reads the code column once,
-- the heaviest query here.
SELECT
    toStartOfMonth(block_timestamp) AS month,
    count() AS deployed,
    uniq(cityHash64(bytecode)) AS distinct_code,
    round(avg(length(bytecode) / 2 - 1)) AS avg_code_bytes
FROM ethereum_contracts
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'deployed, distinct_code';
