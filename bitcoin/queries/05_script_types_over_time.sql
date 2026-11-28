-- How coins have been locked, year by year: pay-to-pubkey in the first years, then addresses
-- (P2PKH, "1..."), script hashes ("3..."), SegWit ("bc1q...", from August 2017), Taproot
-- ("bc1p...", from November 2021), plus the data outputs (nulldata) and the pay-to-anchor outputs of late 2024 on.
-- Shares of outputs created in each year; a scan of two small columns of bitcoin_outputs.
SELECT
    toYear(date) AS year,
    count() AS outputs,
    round(countIf(type = 'pubkey') / outputs * 100, 1) AS p2pk,
    round(countIf(type = 'pubkeyhash') / outputs * 100, 1) AS p2pkh,
    round(countIf(type = 'scripthash') / outputs * 100, 1) AS p2sh,
    round(countIf(type IN ('witness_v0_keyhash', 'witness_v0_scripthash')) / outputs * 100, 1) AS segwit_v0,
    round(countIf(type = 'witness_v1_taproot') / outputs * 100, 1) AS taproot,
    round(countIf(type = 'nulldata') / outputs * 100, 1) AS op_return,
    round(countIf(type NOT IN ('pubkey', 'pubkeyhash', 'scripthash', 'witness_v0_keyhash',
                               'witness_v0_scripthash', 'witness_v1_taproot', 'nulldata')) / outputs * 100, 1) AS other
FROM bitcoin_outputs
GROUP BY year
ORDER BY year;
