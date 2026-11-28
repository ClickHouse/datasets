-- The balance of one address and its whole history, from the two tables sorted by address: what
-- it received is a range of bitcoin_outputs, what it spent a range of bitcoin_inputs, so this
-- reads a few granules of each however large the tables are.
--
-- 1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa is the pay-to-pubkey-hash form of the key Satoshi Nakamoto
-- mined the genesis block with. The genesis reward itself was paid to the bare key and is not
-- under this address (and can never be spent); what the address holds is what people have sent
-- it since, as tribute, and nothing has ever left it.
WITH '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa' AS a
SELECT
    toYear(t) AS year,
    countIf(dir = 'in') AS received_n,
    round(sumIf(v, dir = 'in') / 1e8, 4) AS received_btc,
    countIf(dir = 'out') AS spent_n,
    round(sumIf(v, dir = 'out') / 1e8, 4) AS spent_btc,
    round(sum(sumIf(toInt64(v), dir = 'in') - sumIf(toInt64(v), dir = 'out')) OVER (ORDER BY year) / 1e8, 4) AS balance_btc
FROM (
    SELECT block_timestamp AS t, value AS v, 'in' AS dir FROM bitcoin_outputs WHERE address = a
    UNION ALL
    SELECT block_timestamp AS t, value AS v, 'out' AS dir FROM bitcoin_inputs WHERE address = a)
GROUP BY year
ORDER BY year;
