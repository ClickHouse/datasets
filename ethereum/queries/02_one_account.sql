-- Everything one account sent and received, newest first. vitalik.eth's address; any other works.
--
-- The sent side is a range of ethereum_transactions (sorted by sender); the received side uses
-- the bloom filter index on to_address. Ether is the source's double, so amounts carry about 16
-- significant digits; the fee is exact.
WITH '0xd8da6bf26964af9d7eed9e03e53415d37aa96045' AS a
SELECT block_timestamp, hash,
       if(from_address = a, 'out', 'in') AS direction,
       if(from_address = a, to_address, from_address) AS counterparty,
       round(value / 1e18, 6) AS eth,
       round(receipt_gas_used * receipt_effective_gas_price / 1e18, 6) AS fee_eth,
       receipt_status AS ok,
       left(input, 10) AS method
FROM ethereum_transactions
WHERE from_address = a OR to_address = a
ORDER BY block_number DESC, transaction_index DESC
LIMIT 1000;
