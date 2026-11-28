-- Every contract deployed on Ethereum since 2015, with the code it was deployed with: one row per
-- creation, whether by a transaction or by another contract.
--
--     -- The most-deployed contract code: identical bytecode, deployed again and again
--     -- (proxies, wallets, token templates).
--     SELECT cityHash64(bytecode) AS code, count() AS deployments, any(address) AS example,
--            min(block_timestamp) AS first_seen
--     FROM datasets.ethereum_contracts GROUP BY code ORDER BY deployments DESC LIMIT 10
--
-- An address can appear more than once: a contract that self-destructed could be deployed again
-- at the same address with CREATE2, so the key is (address, block_number). The deploying
-- transaction and its caller are in ethereum_traces (trace_type = 'create', to_address = address).
--
-- AWS Public Blockchain Data, MIT No Attribution (MIT-0); see ethereum/README.md.
ATTACH TABLE datasets.ethereum_contracts UUID 'e5e8a952-f3b6-5a98-9824-7e59d0e4f83a'
(
    address String,
    block_number UInt32,
    bytecode String CODEC(ZSTD(6)) COMMENT 'Deployed (runtime) code, hex',
    block_hash String,
    block_timestamp DateTime('UTC'),
    date Date,
    last_modified DateTime64(6, 'UTC')
)
ENGINE = ReplacingMergeTree(last_modified)
ORDER BY (address, block_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
