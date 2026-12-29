-- Every transaction input on the Bitcoin blockchain: each one spends an earlier output, and the
-- source has already looked that output up, so `address` and `value` are those of the coins
-- being spent - no join needed to know who paid.
--
-- Sorted by address like bitcoin_outputs, so an address's whole spending history is one range,
-- and its balance is sum(bitcoin_outputs.value) - sum(bitcoin_inputs.value) over that address.
--
--     -- Where the coins of the 2010 pizza went next: the transactions that spent from the
--     -- seller's address, then the outputs those transactions created.
--     SELECT o.address, sum(o.value) / 1e8 AS btc
--     FROM datasets.bitcoin_outputs AS o
--     WHERE o.txid IN (SELECT txid FROM datasets.bitcoin_inputs
--                      WHERE address = '17SkEw2md5avVNyYgj6RiXuQKNwkXaxFyQ')
--     GROUP BY o.address ORDER BY btc DESC LIMIT 20
--
-- All inputs of one transaction share their owner under the usual common-input-ownership
-- heuristic, which is how addresses are grouped into wallets ("clusters"): group this table by
-- txid. `txid` and `spent_transaction_hash` have bloom filter indexes for exactly these joins.
-- `txid` also has the projection `by_txid`, explained in bitcoin_outputs.sql.
--
-- A coinbase transaction has no rows here: the source does not list its pseudo-input (its script
-- is bitcoin_blocks.coinbase_param).
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see bitcoin/README.md.
ATTACH TABLE datasets.bitcoin_inputs UUID '3bb4948b-afca-5794-bee6-26044961c636'
(
    address String COMMENT 'Address of the output being spent; empty when its script has none (pay-to-pubkey, bare multisig, non-standard)',
    block_number UInt32 COMMENT 'Block of the spending transaction',
    txid String COMMENT 'The spending transaction',
    input_index UInt32 COMMENT 'Input number within the spending transaction',
    spent_transaction_hash String COMMENT 'txid of the transaction whose output is spent',
    spent_output_index UInt32 COMMENT 'Which output of it (vout)',
    value UInt64 COMMENT 'Satoshis of the output being spent',
    type LowCardinality(String) COMMENT 'Script type of the output being spent',
    required_signatures UInt8,
    sequence UInt32 COMMENT 'nSequence: 0xFFFFFFFF is final; lower values signal replace-by-fee or a relative lock time (BIP 68)',
    block_timestamp DateTime('UTC'),
    date Date,
    script_hex String CODEC(ZSTD(3)) COMMENT 'The unlocking script (scriptSig), hex; empty for a native SegWit input, whose data is in txinwitness',
    script_asm String CODEC(ZSTD(3)),
    txinwitness Array(String) CODEC(ZSTD(3)) COMMENT 'Witness stack items, hex (SegWit, from 2017-08-24); empty for a legacy input',
    last_modified DateTime64(6, 'UTC'),
    INDEX idx_txid txid TYPE bloom_filter(0.001) GRANULARITY 1,
    INDEX idx_spent spent_transaction_hash TYPE bloom_filter(0.001) GRANULARITY 1,
    PROJECTION by_txid (SELECT _part_offset ORDER BY txid) WITH SETTINGS (index_granularity = 1024)
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY (address, block_number, txid, input_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600, deduplicate_merge_projection_mode = 'rebuild';
