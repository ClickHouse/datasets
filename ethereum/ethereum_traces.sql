-- Every internal step of every Ethereum transaction since 2015: each call one contract makes to
-- another, each contract created and destroyed, and the block and uncle rewards. This is where
-- ether moved by contracts shows up - a transfer out of a multisig or a DEX is a trace, not a
-- transaction.
--
-- Sorted by the callee, so everything that ever called or paid a contract or account is one
-- contiguous range; the caller side uses the bloom filter index on `from_address`:
--
--     -- Ether paid into the Tornado Cash 100 ETH pool each month, by any route - directly or
--     -- through its router contract, which a transactions table would not show.
--     SELECT toStartOfMonth(block_timestamp) AS month, count() AS payments, sum(value) / 1e18 AS eth
--     FROM datasets.ethereum_traces
--     WHERE to_address = '0xa160cdab225685da1d56aa342ad8841c3b53f291'
--       AND trace_type = 'call' AND value > 0 AND status = 1
--     GROUP BY month ORDER BY month
--
-- A transaction's top-level call is a trace too, with an empty `trace_address`; the calls it
-- makes are '0', '1', and theirs '0,0', '0,1', and so on. `status` is 0 when the trace or any
-- of its parents reverted, in which case no value moved. Rewards (`trace_type` = 'reward') have
-- no transaction, an empty `from_address` and a NULL `transaction_index`.
--
-- `value` is wei as the source's 64-bit float, like ethereum_transactions.value.
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see ethereum/README.md.
ATTACH TABLE datasets.ethereum_traces UUID 'f12112bd-79fd-5b1e-8b3a-2e1e28b87884'
(
    to_address String COMMENT 'The callee; the new contract for a create; the beneficiary of a reward or a selfdestruct',
    block_number UInt32,
    trace_id String COMMENT 'Unique: <trace_type>_<transaction hash>_<trace address>, or reward_<block>_<n>',
    from_address String COMMENT 'The caller; empty for a reward',
    transaction_hash String COMMENT 'Empty for a reward',
    transaction_index Nullable(UInt32) COMMENT 'NULL for a reward',
    trace_address String COMMENT 'Position in the call tree, comma-separated child indexes; empty for the top-level call',
    trace_type LowCardinality(String) COMMENT 'call, create, suicide (selfdestruct) or reward',
    call_type LowCardinality(String) COMMENT 'call, delegatecall, staticcall or callcode; empty unless trace_type is call',
    reward_type LowCardinality(String) COMMENT 'block or uncle; empty unless trace_type is reward',
    value Float64 COMMENT 'Wei moved, as the source''s double',
    status UInt8 COMMENT '1 success, 0 reverted (this trace or a parent)',
    error String COMMENT 'Why it reverted, e.g. Reverted, Out of gas; empty on success',
    gas Nullable(UInt64) COMMENT 'Gas provided; NULL for rewards and selfdestructs',
    gas_used Nullable(UInt64),
    subtraces UInt32 COMMENT 'Number of direct child traces',
    input String CODEC(ZSTD(3)) COMMENT 'Call data, or the init code of a create; hex',
    output String CODEC(ZSTD(3)) COMMENT 'Return data, or the deployed code of a create; hex',
    block_hash String,
    block_timestamp DateTime('UTC'),
    date Date,
    last_modified DateTime64(6, 'UTC'),
    INDEX idx_from from_address TYPE bloom_filter(0.001) GRANULARITY 1,
    INDEX idx_tx transaction_hash TYPE bloom_filter(0.001) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY (to_address, block_number, trace_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
