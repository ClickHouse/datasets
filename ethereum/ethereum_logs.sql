-- Every event log emitted by an Ethereum contract since 2015: token transfers, swaps, approvals,
-- ownership changes - anything a contract announced with LOG0..LOG4.
--
-- Sorted by the emitting contract, so a contract's events are one contiguous range. `topics[1]`
-- is the event signature hash and `topics[2..4]` its indexed arguments; an address used as an
-- indexed argument is left-padded to 32 bytes. The bloom filter index on `topics` makes
-- has(topics, x) - every event naming an account, whichever contract emitted it - a skip scan:
--
--     -- ERC-20 Transfer events received by an address, any token: the topic is the address
--     -- padded to 32 bytes, and topics[3] is the recipient.
--     SELECT block_timestamp, address AS token, transaction_hash
--     FROM datasets.ethereum_logs
--     WHERE has(topics, '0x000000000000000000000000d8da6bf26964af9d7eed9e03e53415d37aa96045')
--       AND topics[1] = '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef'
--       AND topics[3] = '0x000000000000000000000000d8da6bf26964af9d7eed9e03e53415d37aa96045'
--     ORDER BY block_number DESC LIMIT 20
--
-- `data` holds the non-indexed arguments, 32-byte words in hex. For an ERC-20 Transfer it is the
-- exact amount, which ethereum_token_transfers.value only carries as a double:
-- reinterpretAsUInt256(reverse(unhex(substring(data, 3)))).
--
-- `log_index` counts logs within the block, so (block_number, log_index) identifies a log.
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see ethereum/README.md.
ATTACH TABLE datasets.ethereum_logs UUID '9ce5301e-6941-5c86-82b1-a193408fb78b'
(
    address String COMMENT 'The contract that emitted the log',
    block_number UInt32,
    log_index UInt32 COMMENT 'Position among the block''s logs',
    transaction_hash String,
    transaction_index UInt32,
    topics Array(String) COMMENT 'topics[1] is the event signature (keccak256 of e.g. Transfer(address,address,uint256)); up to three indexed arguments follow',
    data String CODEC(ZSTD(3)) COMMENT 'Non-indexed arguments, hex',
    block_hash String,
    block_timestamp DateTime('UTC'),
    date Date,
    last_modified DateTime64(6, 'UTC'),
    INDEX idx_topics topics TYPE bloom_filter(0.01) GRANULARITY 1,
    INDEX idx_tx transaction_hash TYPE bloom_filter(0.001) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY (address, block_number, log_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
