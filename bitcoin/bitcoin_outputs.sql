-- Every transaction output ever created on the Bitcoin blockchain: who received how much, and when.
--
-- Sorted by address, so everything an address ever received is one contiguous range. Its balance
-- is what it received here minus what it spent in bitcoin_inputs, which is sorted the same way:
--
--     SELECT (SELECT sum(value) FROM datasets.bitcoin_outputs WHERE address = '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa')
--          - (SELECT sum(value) FROM datasets.bitcoin_inputs  WHERE address = '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa')
--            AS balance_satoshis
--
-- An output is spent when an input names it: bitcoin_inputs.(spent_transaction_hash,
-- spent_output_index) = (txid, output_index) here. `txid` has an index (below), so the outputs of a
-- given set of transactions - the other side of a flow - are found without a full scan.
--
-- The projection `by_txid` is an index: the txids in order, each with the position of its row. The
-- bloom filter lets one granule in a thousand through by mistake, for every txid asked for, so
-- looking up 500 of them read more than a billion rows. The projection's granules are small (1,024
-- rows) because it is ignored where it would read more than a million rows of one part
-- (`max_projection_rows_to_use_projection_index`), which 500 txids at the usual 8,192 would.
--
-- `address` is empty where the script has no address form: OP_RETURN data outputs (`nulldata`),
-- bare multisig, non-standard scripts, and pay-to-pubkey (`pubkey`) - which is how most coins of
-- 2009 and 2010 were paid, the genesis reward included. Those are found by `script_hex`. The
-- "1A1zP1..." address in the example above is the P2PKH form of the genesis public key, so it
-- holds what people have sent to it since, not the genesis 50 BTC.
--
-- Amounts are integer satoshis, rounded back from the source's floating-point BTC; no amount
-- is lost doing so, as bitcoin_transactions explains.
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see bitcoin/README.md.
ATTACH TABLE datasets.bitcoin_outputs UUID 'bdd65a98-f697-5465-bcba-eb002c1ea51d'
(
    address String COMMENT 'Base58 or bech32 address; empty when the script has none (see the table comment)',
    block_number UInt32,
    txid String COMMENT 'The transaction that created the output',
    output_index UInt32 COMMENT 'Output number within the transaction (vout)',
    value UInt64 COMMENT 'Satoshis',
    type LowCardinality(String) COMMENT 'Script type: witness_v0_keyhash, pubkeyhash, scripthash, witness_v1_taproot, witness_v0_scripthash, nulldata, pubkey, multisig, anchor, witness_unknown, nonstandard',
    required_signatures UInt8 COMMENT 'Signatures needed to spend; 0 where not applicable',
    is_coinbase Bool COMMENT 'Created by a coinbase transaction: block subsidy and fees',
    block_timestamp DateTime('UTC'),
    date Date,
    script_hex String CODEC(ZSTD(3)) COMMENT 'The locking script (scriptPubKey), hex',
    script_asm String CODEC(ZSTD(3)) COMMENT 'The same script disassembled into opcodes',
    last_modified DateTime64(6, 'UTC'),
    INDEX idx_txid txid TYPE bloom_filter(0.001) GRANULARITY 1,
    PROJECTION by_txid (SELECT _part_offset ORDER BY txid) WITH SETTINGS (index_granularity = 1024)
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY (address, block_number, txid, output_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600, deduplicate_merge_projection_mode = 'rebuild';
