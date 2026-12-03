# ethereum — every block, transaction, log, token transfer, trace and contract of Ethereum since 2015

The whole Ethereum mainnet from 2015-07-30 to yesterday, as AWS exports it from its own Erigon
node: 26.5 million blocks, 3.88 billion transactions with their receipts, 7.97 billion event
logs, 4.23 billion token transfers, 19.5 billion traces - every internal call, creation,
self-destruct and reward - and 110 million contract deployments. Each table is sorted by the
address people look things up by, so one account's or one contract's history is a range, not a
scan.

- Source: [AWS Public Blockchain Data](https://registry.opendata.aws/aws-public-blockchain/),
  `s3://aws-public-blockchain/v1.0/eth/` (us-east-2, anonymous): `blocks/`, `transactions/`,
  `logs/`, `token_transfers/`, `traces/`, `contracts/`, one snappy Parquet file per UTC day; field
  layout of [ethereum-etl](https://github.com/blockchain-etl/ethereum-etl), schema in
  [digital-assets-examples](https://github.com/aws-samples/digital-assets-examples/blob/main/analytics/consumer/schema/eth.md)
- License: **MIT No Attribution** (MIT-0). The registry entry gives its license as
  [digital-assets-examples/LICENSE](https://github.com/aws-samples/digital-assets-examples/blob/main/LICENSE):
  "Permission is hereby granted, free of charge, to any person obtaining a copy of this software
  and associated documentation files (the "Software"), to deal in the Software without
  restriction, including without limitation the rights to use, copy, modify, merge, publish,
  distribute, sublicense, and/or sell copies of the Software". AWS describes the data as
  experimental and not recommended for production use. The chain itself is public record.
- Updates: daily at 07:45 UTC; AWS publishes each day between about 01:45 and 04:00 UTC the next
  morning

## Tables

| Table | Rows (2026-11-27) | Sorted by | Description |
|---|---|---|---|
| `ethereum_blocks` | 26,509,993 | number | block headers, 1 to the tip |
| `ethereum_transactions` | 3,875,528,344 | from_address, nonce | transactions with their receipts |
| `ethereum_logs` | 7,974,342,545 | address (the emitting contract) | event logs: topics and data |
| `ethereum_token_transfers` | 4,231,444,561 | token_address | Transfer events, decoded: ERC-20 amounts and ERC-721 token ids |
| `ethereum_traces` | 19,485,169,348 | to_address (the callee) | internal calls, creates, self-destructs, rewards |
| `ethereum_contracts` | 110,133,688 | address | deployed contract code |
| `ethereum_days` | 6 per day | | the load ledger |

About 7.1 TiB of Parquet at the source (traces 4.0 TiB, transactions 1.4, logs 1.2, token
transfers 0.47); an estimated 3.4 TiB here, from 2026-11-19 loaded locally at 0.29 (logs) to 0.55
(contracts) of its Parquet size, traces 0.51. The other side of each lookup - the recipient of a
transaction, the caller of a trace, either party of a token transfer, and any transaction hash -
has a bloom filter index, and so do log topics, so `has(topics, <padded address>)` finds every
event that names an account whichever contract emitted it.

## Things to know before querying

- **Addresses and hashes** are lower-case hex strings with `0x`. An address as an indexed log
  topic is left-padded to 32 bytes (`0x000000000000000000000000` + the 40 hex digits).
- **`value` is a double.** The source stores wei amounts (`ethereum_transactions.value`,
  `ethereum_traces.value`) and token amounts (`ethereum_token_transfers.value`) as 64-bit floats,
  so anything above 2^53 units - 0.009 ETH, or a millionth of most 18-decimal tokens - carries
  about 16 significant digits, not the exact integer. Nothing in the source has exact ether
  amounts. For tokens the exact amount is in the Transfer log's `data`
  ([queries/03](queries/03_exact_usdc_transfers.sql) decodes it to UInt256).
- **Internal transfers are traces.** Ether that a contract sends - a multisig paying out, a DEX
  unwrapping WETH, a staking pool depositing - is a trace, not a transaction. A transaction's
  top-level call is also a trace, with an empty `trace_address`; `status = 0` means it or a
  parent reverted and nothing moved.
- **Missing values** are '' (or NULL in the few Nullable columns). The source spells them three
  ways - NULL, '' and the string 'None', which its exporter leaked from Python - and the loader
  makes them one. A contract creation has an empty `to_address`.
- **The genesis block is not in the source**, so its allocation is not in any table; blocks start
  at 1.
- **Token transfers start on 2015-10-27, have 36 empty days before 2016-01-17, and no file for
  2020-11-01** - AWS never wrote that day, though the other five tables have it. The logs have
  that day's Transfer events.
- **Since the Merge** (block 15,537,394, 2022-09-15) `difficulty` is 0 and `miner` is the fee
  recipient a validator named; `total_difficulty` is NULL in the files written since April 2024.
  The source has no withdrawals, blob gas or beacon root columns.
- **Token transfers include NFTs.** ERC-721 Transfer events share the ERC-20 signature, and
  `value` is then the token id, not an amount; they are the rows whose log has four topics.
- ERC-20 decimals and token names are not in the source.

## How it is loaded

The writer reads the Parquet straight from S3 with `s3(..., NOSIGN)`; nothing touches local disk.
A unit of work is one table and a run of consecutive days (up to 16 GB of Parquet or 92 days - a
few units for 2015-2016, about a week of recent traces), inserted into a staging table of its
own, compacted, checked day by day against the Parquet row counts, recorded in `ethereum_days`,
and only then moved into the table. The ledger row names the staging table, so a run that dies
between the record and the move finishes the move next time, and one that dies before the record
drops the half-built table. `lib.sh` has the details and the source's traps; its engine is shared
word for word with [bitcoin](../bitcoin/).

Each run lists the whole archive (about 25,000 objects, under a minute) and loads every complete
day whose file names, sizes and ETags differ from the ledger's. AWS rewrites past days - some 25
since its bulk export of 2025-09-30, most within a few days, 2025-01-13 a whole year later - and
the tables are ReplacingMergeTree on their keys, so a reloaded day replaces rather than adds;
until the background merge it is counted twice and `FINAL` is exact. The same keys collapse a row
the source carries twice: `ethereum_contracts` has one on 2017-02-14 (contract
`0x0a5d5219346f18c045e16f35cc5d7ed49f0a93da`, twice in one file, 22 µs apart), and the ledger
counts it once. The load logs every such repeat.

One file needs care: a row group of 2017-06-01's traces is 100,003 calls and 9.2 GiB uncompressed,
with inputs up to a megabyte each. Traces are read in blocks of 1,024 rows for that reason, and
that one unit still needs about 14 GB; `ETHEREUM_MAX_MEMORY` (24 GB by default) caps each insert.

Full load: 7.1 TiB read at two units at a time, every unit written twice (the insert, then the
compaction before the move). An estimated 1.5-3 days on the writer, most of it traces (a recent
day of the three big tables, 4.9 GB of Parquet, inserts in 48 s at 4 read threads on tmpfs, so the
writer's R2 uploads and the compactions set the pace); loading the
other five tables first is `ETHEREUM_TABLES="ethereum_blocks ethereum_transactions ethereum_logs
ethereum_token_transfers ethereum_contracts"`. `ETHEREUM_JOBS`, `ETHEREUM_UNIT_BYTES` and
`ETHEREUM_THREADS` tune it; `ETHEREUM_FROM` and `ETHEREUM_TO` narrow a smoke test.

## Example queries

- [01](queries/01_ethereum_by_month.sql) Ethereum by month: blocks, transactions, gas, base fee and ether burned
- [02](queries/02_one_account.sql) everything one account sent and received
- [03](queries/03_exact_usdc_transfers.sql) the largest USDC transfers of the last 30 days, to the exact unit, from the logs
- [04](queries/04_ether_staked.sql) ether deposited into the beacon chain each month, by any route
- [05](queries/05_tokens_by_transfers.sql) the most-transferred tokens of the last week
- [06](queries/06_contract_deployments.sql) contracts deployed per month, and how many were copies
