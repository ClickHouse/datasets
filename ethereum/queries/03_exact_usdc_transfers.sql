-- The largest USDC transfers of the last 30 days, to the exact unit. ethereum_token_transfers
-- carries `value` as the source's double; the Transfer log itself has the amount as a 256-bit
-- integer in `data`, and logs are sorted by contract, so one token's events are one range.
--
-- topics[1] is keccak256("Transfer(address,address,uint256)"); topics[2] and [3] are the sender
-- and the recipient, padded to 32 bytes. USDC has 6 decimals.
SELECT block_timestamp, transaction_hash,
       concat('0x', right(topics[2], 40)) AS sender,
       concat('0x', right(topics[3], 40)) AS recipient,
       reinterpretAsUInt256(reverse(unhex(substring(data, 3)))) AS units,
       toDecimal256(toString(units), 6) / 1000000 AS usdc
FROM ethereum_logs
WHERE address = '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48'
  AND topics[1] = '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef'
  AND block_timestamp >= now() - INTERVAL 30 DAY
ORDER BY units DESC
LIMIT 1000;
