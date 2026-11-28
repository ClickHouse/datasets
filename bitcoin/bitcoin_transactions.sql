-- Every Bitcoin transaction since 2009, one row per transaction, without its inputs and outputs:
-- those are rows of bitcoin_inputs and bitcoin_outputs, keyed by the same txid.
--
--     -- Fees paid per year, in BTC, and the share of transactions that pay more than 0.001 BTC.
--     SELECT toYear(block_timestamp) AS year, sum(fee) / 1e8 AS fees_btc,
--            round(countIf(fee > 100000) / count(), 4) AS share_over_100k_sat
--     FROM datasets.bitcoin_transactions WHERE NOT is_coinbase GROUP BY year ORDER BY year
--
-- Amounts are integer satoshis (1 BTC = 100,000,000). The source carries them as floating-point
-- BTC; at most 2.1e15 satoshis is well inside a double's 2^53 integers, so the nearest double
-- identifies the satoshi amount uniquely and the loader rounds value x 1e8 back to it.
--
-- Sorted by position in the chain. A lookup by txid uses the bloom filter index and reads a few
-- granules; `txid` is not unique on its own, because two coinbase transactions of 2010 were
-- repeated verbatim in later blocks (the BIP 30 duplicates), so the key is (block_number, transaction_index).
--
-- `txid` and `hash` differ for SegWit transactions: `hash` is the witness hash (wtxid), and the
-- chain, inputs and block explorers refer to transactions by `txid`.
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see bitcoin/README.md.
ATTACH TABLE datasets.bitcoin_transactions UUID 'e1085b9f-e5b8-55d5-80e6-4b30747d32d7'
(
    block_number UInt32,
    transaction_index UInt32 COMMENT 'Position in the block; the coinbase is 0',
    txid String COMMENT 'Transaction id, 64 hex characters, as inputs and explorers refer to it',
    hash String COMMENT 'Witness transaction id (wtxid); equal to txid for a transaction without witness data',
    block_hash String,
    block_timestamp DateTime('UTC'),
    date Date COMMENT 'The UTC day of the block time',
    is_coinbase Bool COMMENT 'The first transaction of a block, which creates the subsidy and collects the fees',
    input_count UInt32 COMMENT '0 for a coinbase transaction: the source does not list its pseudo-input',
    output_count UInt32,
    input_value UInt64 COMMENT 'Satoshis spent; 0 for a coinbase transaction',
    output_value UInt64 COMMENT 'Satoshis created',
    fee UInt64 COMMENT 'Satoshis: input_value - output_value; 0 for a coinbase transaction',
    size UInt32 COMMENT 'Bytes, including witness data',
    virtual_size UInt32 COMMENT 'Virtual bytes: weight / 4, rounded up; what fee rates are quoted per',
    version Int64,
    lock_time UInt32 COMMENT 'Below 500,000,000 a block height, otherwise a Unix time',
    last_modified DateTime64(6, 'UTC'),
    INDEX idx_txid txid TYPE bloom_filter(0.001) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY (block_number, transaction_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
