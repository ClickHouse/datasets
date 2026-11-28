-- Token transfers on Ethereum since 2015: one row per Transfer(address,address,uint256) event, as
-- ethereum-etl decodes them from the logs. That is ERC-20, and also ERC-721 NFTs, whose event has
-- the same signature with the token id as a fourth topic: for those `value` is the token id, not
-- an amount. On 2026-11-19 the 3,847,511 rows were exactly the day's Transfer logs: 3,807,556
-- with three topics (ERC-20), 39,953 with four (ERC-721) and 2 with one.
--
-- Sorted by token contract, so one token's whole transfer history is one contiguous range;
-- `from_address` and `to_address` have bloom filter indexes for the per-wallet view:
--
--     -- USDT moved per month, in millions (USDT has 6 decimals).
--     SELECT toStartOfMonth(block_timestamp) AS month, round(sum(value) / 1e6 / 1e6) AS musdt
--     FROM datasets.ethereum_token_transfers
--     WHERE token_address = '0xdac17f958d2ee523a2206206994597c13d831ec7'
--     GROUP BY month ORDER BY month
--
-- `value` is in the token's smallest unit and is a 64-bit float in the source: about 16
-- significant digits. The exact amount is in the matching row of ethereum_logs,
-- (block_number, log_index): `data` for ERC-20, topics[4] for an NFT's token id. Decimals are per
-- token and are not in this dataset.
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see ethereum/README.md.
ATTACH TABLE datasets.ethereum_token_transfers UUID 'fe738676-a103-53fa-8697-4879f103529a'
(
    token_address String COMMENT 'The token contract',
    block_number UInt32,
    log_index UInt32 COMMENT 'The Transfer log''s position in the block: ethereum_logs.(block_number, log_index)',
    from_address String COMMENT '0x000...000 for a mint',
    to_address String COMMENT '0x000...000 for a burn',
    value Float64 COMMENT 'Smallest token units, as the source''s double (see the table comment)',
    transaction_hash String,
    block_hash String,
    block_timestamp DateTime('UTC'),
    date Date,
    last_modified DateTime64(6, 'UTC'),
    INDEX idx_from from_address TYPE bloom_filter(0.001) GRANULARITY 1,
    INDEX idx_to to_address TYPE bloom_filter(0.001) GRANULARITY 1,
    INDEX idx_tx transaction_hash TYPE bloom_filter(0.001) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY (token_address, block_number, log_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
