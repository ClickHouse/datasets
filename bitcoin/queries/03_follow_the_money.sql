-- Where the 10,000 BTC of the pizza went. On 2010-05-22 Laszlo Hanyecz paid 10,000 BTC from
-- 1XPTgDRhN8RFnzniWCddobD9iKZatrvH4 for two pizzas, in transaction a1075db5...d48d of block
-- 57,043; the coins went to 17SkEw2md5avVNyYgj6RiXuQKNwkXaxFyQ. This follows them one hop on:
-- the transactions that spent from that address, and the addresses those transactions paid.
--
-- The first step is a range of bitcoin_inputs (sorted by address); the second finds those
-- transactions' outputs through the bloom filter index on bitcoin_outputs.txid, so neither step
-- scans a table. Change returning to the address itself is left out. All the inputs of one
-- transaction are presumed to belong to one wallet - the common-input-ownership heuristic chain
-- analysis groups addresses into clusters with - so the other inputs of these transactions are
-- the same owner's other addresses.
WITH '17SkEw2md5avVNyYgj6RiXuQKNwkXaxFyQ' AS a
SELECT o.address, count() AS payments, round(sum(o.value) / 1e8, 8) AS btc,
       min(o.block_timestamp) AS first, max(o.block_timestamp) AS last
FROM bitcoin_outputs AS o
WHERE o.txid IN (SELECT txid FROM bitcoin_inputs WHERE address = a)
  AND o.address != a
GROUP BY o.address
ORDER BY btc DESC
LIMIT 1000;
