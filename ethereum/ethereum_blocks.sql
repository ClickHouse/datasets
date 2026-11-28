-- Every block of the Ethereum mainnet since block 1 of 2015-07-30, one row per block.
--
--     -- Gas used and the base fee by month, around the London (EIP-1559) and Merge upgrades.
--     SELECT toStartOfMonth(timestamp) AS month, round(avg(gas_used) / 1e6, 2) AS avg_mgas,
--            round(avg(base_fee_per_gas) / 1e9, 2) AS avg_base_fee_gwei, max(difficulty) AS max_difficulty
--     FROM datasets.ethereum_blocks WHERE timestamp >= '2021-06-01' AND timestamp < '2023-01-01'
--     GROUP BY month ORDER BY month
--
-- From AWS Public Blockchain Data (s3://aws-public-blockchain/v1.0/eth/blocks/), which AWS builds
-- from its own Erigon node in the field layout of the open-source ethereum-etl. The genesis block
-- (number 0, the initial allocation) is not in the source.
--
-- Since the Merge (block 15,537,394, 2022-09-15) `difficulty` is 0 and `miner` is the fee
-- recipient chosen by the validator. The source has no withdrawals, blob gas or beacon root
-- columns, which later upgrades added to the header.
--
-- ReplacingMergeTree, because AWS occasionally rewrites a past day and the loader reloads it;
-- the newest `last_modified` wins. Until the merge, a reloaded block is counted twice; FINAL is
-- exact.
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see ethereum/README.md.
ATTACH TABLE datasets.ethereum_blocks UUID 'e4d613e3-f17a-5082-a584-c81a360aaf85'
(
    number UInt32,
    hash String,
    parent_hash String,
    timestamp DateTime('UTC'),
    date Date COMMENT 'The UTC day of the block time; the source''s partition',
    miner String COMMENT 'Beneficiary of the block: the miner before the Merge, the validator''s fee recipient after',
    gas_limit UInt64,
    gas_used UInt64,
    base_fee_per_gas Nullable(UInt64) COMMENT 'Wei per gas, burned (EIP-1559); NULL before London, block 12,965,000',
    transaction_count UInt32,
    size UInt32 COMMENT 'Bytes',
    difficulty Float64 COMMENT '0 since the Merge',
    total_difficulty Nullable(Float64) COMMENT 'NULL in the files AWS has written since 2024-04, which dropped the column',
    nonce String,
    extra_data String COMMENT 'Hex; free-form, usually the client or pool name',
    sha3_uncles String,
    logs_bloom String CODEC(ZSTD(3)),
    transactions_root String,
    state_root String,
    receipts_root String,
    last_modified DateTime64(6, 'UTC') COMMENT 'When AWS wrote this row; the version a reloaded day replaces by'
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY number
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
