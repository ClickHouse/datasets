-- Text that people wrote into the blockchain with OP_RETURN, the provably unspendable output that
-- carries up to 80 bytes of data: Omni and Counterparty token protocols, timestamping services,
-- and messages. Outputs without an address sort first in bitcoin_outputs, so the nulldata rows of
-- a period are a narrow range - no full scan.
--
-- The script is OP_RETURN (6a), a push opcode, then the data; the data decoded as UTF-8 is kept
-- when it is mostly printable.
SELECT block_timestamp, txid, msg
FROM (
    SELECT block_timestamp, txid,
           unhex(replaceRegexpOne(script_hex, '^6a(4c[0-9a-f]{2}|4d[0-9a-f]{4}|[0-9a-f]{2})', '')) AS msg
    FROM bitcoin_outputs
    WHERE address = '' AND type = 'nulldata'
      AND block_number BETWEEN 400000 AND 410000)
WHERE length(msg) >= 12 AND isValidUTF8(msg)
  AND countMatches(msg, '[[:alpha:] ]') >= 0.8 * lengthUTF8(msg)
ORDER BY block_timestamp
LIMIT 1000;
