-- Every block of the Bitcoin blockchain since the genesis block of 2009-01-03, one row per block.
--
--     SELECT toYear(timestamp) AS year, count() AS blocks, round(avg(size) / 1e6, 2) AS avg_mb,
--            sum(transaction_count) AS transactions
--     FROM datasets.bitcoin_blocks GROUP BY year ORDER BY year
--
-- From AWS Public Blockchain Data (s3://aws-public-blockchain/v1.0/btc/blocks/), which AWS
-- builds from its own Bitcoin Core node in the field layout of the open-source bitcoin-etl.
-- Blocks of the main chain only: orphaned blocks are not in the source.
--
-- ReplacingMergeTree, because AWS occasionally rewrites a past day and the loader then reloads
-- it; the newest `last_modified` wins. Until the merge, a reloaded block is counted twice and
-- FINAL is exact.
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see bitcoin/README.md.
ATTACH TABLE datasets.bitcoin_blocks UUID '0020d442-791b-5865-b6f0-95c93842761d'
(
    number UInt32 COMMENT 'Block height; the genesis block is 0',
    hash String COMMENT 'Block hash, 64 hex characters',
    timestamp DateTime('UTC') COMMENT 'Block time from the header, set by the miner: not monotonic, may run up to two hours ahead',
    mediantime DateTime('UTC') COMMENT 'Median time of the previous eleven blocks; monotonic, used for lock times',
    date Date COMMENT 'The UTC day of the block time; the source''s partition',
    previousblockhash String COMMENT 'Empty for the genesis block',
    merkle_root String,
    version Int64 COMMENT 'Header version; since BIP 9 a bit field of soft-fork signals',
    nonce UInt32,
    bits String COMMENT 'Compact difficulty target, hex',
    difficulty Float64,
    chainwork String COMMENT 'Cumulative expected hashes of the chain up to this block, hex',
    size UInt32 COMMENT 'Bytes, including witness data',
    stripped_size UInt32 COMMENT 'Bytes, without witness data',
    weight UInt32 COMMENT 'Weight units: 3 x stripped_size + size; at most 4,000,000',
    transaction_count UInt32 COMMENT 'Including the coinbase transaction',
    coinbase_param String CODEC(ZSTD(3)) COMMENT 'The coinbase script as hex: block height (BIP 34), extra nonce, and whatever the miner wrote there - pool tags, The Times headline in block 0',
    last_modified DateTime64(6, 'UTC') COMMENT 'When AWS wrote this row; the version a reloaded day replaces by'
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY number
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
