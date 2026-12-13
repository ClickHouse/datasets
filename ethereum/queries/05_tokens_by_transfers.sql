-- The most-transferred tokens of the last seven days, by transfers and by distinct wallets.
-- Every Transfer of every contract is in ethereum_token_transfers; the date filter cannot use
-- the sort key (token first), so this scans the date column of the table and reads the rest only
-- for the matching granules.
SELECT token_address,
       count() AS transfers,
       uniq(from_address) AS senders,
       uniq(to_address) AS recipients
FROM ethereum_token_transfers
WHERE date >= today() - 7
GROUP BY token_address
ORDER BY transfers DESC
LIMIT 1000;
