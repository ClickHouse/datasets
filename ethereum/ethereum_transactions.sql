-- Every Ethereum transaction since 2015, with its receipt: who sent what to whom, at what price,
-- and whether it succeeded.
--
-- Sorted by sender, so an account's outgoing history is one contiguous range in nonce order. The
-- receiving side - every transaction sent to a contract or an account - uses the bloom filter
-- index on `to_address`, as does a lookup by `hash`:
--
--     SELECT block_timestamp, hash, from_address, value / 1e18 AS eth, receipt_status
--     FROM datasets.ethereum_transactions
--     WHERE from_address = '0xd8da6bf26964af9d7eed9e03e53415d37aa96045'
--        OR to_address = '0xd8da6bf26964af9d7eed9e03e53415d37aa96045'
--     ORDER BY block_number DESC LIMIT 20
--
-- Addresses and hashes are lower-case hex with the 0x prefix. `to_address` is empty for a
-- contract creation, and the new contract is `receipt_contract_address`.
--
-- `value` is wei as a 64-bit float: the source stores it as a double, so amounts above 2^53 wei
-- (about 0.009 ETH) carry about 16 significant digits, not an exact integer. Nothing downstream
-- can recover the exact figure - the traces have the same column, the same way. Gas and gas
-- prices are exact integers.
--
-- Internal transfers made by contracts are not transactions: they are rows of ethereum_traces.
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see ethereum/README.md.
ATTACH TABLE datasets.ethereum_transactions UUID '4bb01dd1-5bc2-5969-a2ec-0f54408adf0a'
(
    from_address String,
    nonce UInt64 COMMENT 'The sender''s transaction count before this one: (from_address, nonce) is unique',
    block_number UInt32,
    transaction_index UInt32 COMMENT 'Position in the block',
    hash String,
    to_address String COMMENT 'Empty for a contract creation',
    value Float64 COMMENT 'Wei, as the source''s double: about 16 significant digits (see the table comment)',
    transaction_type UInt8 COMMENT '0 legacy, 1 access list (EIP-2930), 2 dynamic fee (EIP-1559), 3 blob (EIP-4844), 4 set code (EIP-7702)',
    gas UInt64 COMMENT 'Gas limit the sender allowed',
    gas_price UInt64 COMMENT 'Wei per gas offered; for type 2 and later, the effective price',
    max_fee_per_gas UInt64 COMMENT 'Wei per gas; 0 for legacy and access-list transactions',
    max_priority_fee_per_gas UInt64 COMMENT 'Wei per gas; 0 for legacy and access-list transactions',
    receipt_status UInt8 COMMENT '1 success, 0 failure. Receipts before Byzantium (block 4,370,000) carried no status; the node derives one',
    receipt_gas_used UInt64,
    receipt_cumulative_gas_used UInt64,
    receipt_effective_gas_price UInt64 COMMENT 'Wei per gas actually paid; the fee is receipt_gas_used x this',
    receipt_contract_address String COMMENT 'The contract a creation made; empty otherwise',
    input String CODEC(ZSTD(3)) COMMENT 'Call data, hex: the first 4 bytes after 0x select the contract function',
    block_hash String,
    block_timestamp DateTime('UTC'),
    date Date,
    last_modified DateTime64(6, 'UTC'),
    INDEX idx_to to_address TYPE bloom_filter(0.001) GRANULARITY 1,
    INDEX idx_hash hash TYPE bloom_filter(0.001) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY (from_address, nonce, block_number, transaction_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
