# bitcoin — every block, transaction, input and output of the Bitcoin blockchain since 2009

The whole Bitcoin ledger from the genesis block of 2009-01-03 to yesterday, as AWS exports it
from its own Bitcoin Core node: 0.98 million blocks, 1.49 billion transactions, 3.58 billion
inputs and 4.04 billion outputs, with every address and amount. Sorted so that the questions
people actually ask of a blockchain - what does this address hold, where did these coins go -
read a few granules rather than the table.

- Source: [AWS Public Blockchain Data](https://registry.opendata.aws/aws-public-blockchain/),
  `s3://aws-public-blockchain/v1.0/btc/` (us-east-2, anonymous): `blocks/` and `transactions/`,
  one snappy Parquet file per UTC day; schema in
  [digital-assets-examples](https://github.com/aws-samples/digital-assets-examples/blob/main/analytics/consumer/schema/btc.md)
- License: **MIT No Attribution** (MIT-0). The registry entry gives its license as
  [digital-assets-examples/LICENSE](https://github.com/aws-samples/digital-assets-examples/blob/main/LICENSE):
  "Permission is hereby granted, free of charge, to any person obtaining a copy of this software
  and associated documentation files (the "Software"), to deal in the Software without
  restriction, including without limitation the rights to use, copy, modify, merge, publish,
  distribute, sublicense, and/or sell copies of the Software". AWS describes the data as
  experimental and not recommended for production use. The chain itself is public record.
- Updates: daily at 07:30 UTC; AWS publishes each day by about 00:35 UTC the next morning

## Tables

| Table | Rows (2026-11-27) | Description |
|---|---|---|
| `bitcoin_blocks` | 977,866 | one per block, height 0 to the tip |
| `bitcoin_transactions` | 1,487,881,126 | one per transaction, with fee and totals, without the inputs and outputs |
| `bitcoin_inputs` | 3,579,597,241 | one per input: the output it spends, its address and value; sorted by address |
| `bitcoin_outputs` | 4,036,080,274 | one per output: address, value, script; sorted by address |
| `bitcoin_days` | 4 per day | the load ledger: which files each day came from and the rows it gave |

About 2.0 TiB of Parquet at the source, an estimated 1.3 TiB here (measured on sample days at
0.65 of the Parquet size, bloom filter indexes included).

## Why inputs and outputs are tables of their own

The source keeps each transaction's inputs and outputs as nested arrays. That shape answers
"what is in this transaction" and nothing else: the balance of an address, or the path of a
coin, would be a scan of every array of 1.5 billion transactions. So they are split out, one row
per input and per output, **sorted by address**:

```sql
-- The balance of an address: what it received minus what it spent. Two ranges, not two scans.
SELECT (SELECT sum(value) FROM datasets.bitcoin_outputs WHERE address = '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa')
     - (SELECT sum(value) FROM datasets.bitcoin_inputs  WHERE address = '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa')
       AS satoshis
```

This works because the source has already resolved every input to the output it spends: an input
row carries the **address and value of the coins being spent**, so no join is needed to know who
paid. Following money from transaction to transaction is a join on `txid`, which has a bloom
filter index in all three transaction tables (and `spent_transaction_hash` in inputs, for "who
spent this output"). In inputs and outputs `txid` also has a projection that works as an exact
index, so a lookup of hundreds of transactions reads only the granules that hold them. Grouping
the inputs of a transaction gives the common-input-ownership clusters chain analysis is built on
([queries/03](queries/03_follow_the_money.sql) follows the 2010 pizza coins a hop further).

The cost is that a transaction's own row no longer lists its addresses: join to inputs or
outputs by `txid`. The tables are sorted by `(address, block_number, txid, index)`, so a range of
one address is also in chain order.

## Amounts

Integer **satoshis** (1 BTC = 100,000,000), everywhere. The source carries floating-point BTC; a
21 million BTC is 2.1e15 satoshis, well inside the 2^53 integers a double holds exactly, so
the loader rounds `value * 1e8` back to the integer it came from without losing a satoshi, and the monitor checks that `fee = input_value -
output_value` still holds, to the satoshi, for every transaction of the last month (it held for all
843,894 transactions of the sample days tested).

## What is not here, and the source's own gaps

- **The coinbase input.** A coinbase transaction has no input rows and `input_count = 0`; its
  script - the block height, the extra nonce, and the miner's message, including The Times
  headline of the genesis block - is `bitcoin_blocks.coinbase_param`.
- **Addresses for scripts without one.** `address` is empty for pay-to-pubkey outputs (the
  coins of 2009-2010, the genesis reward among them), bare multisig, OP_RETURN data and
  non-standard scripts; `script_hex` has them. A P2PK coin is therefore not under its
  "1..." address here, and an address balance does not include it.
- **Orphaned blocks**, mempool and unconfirmed transactions: the source has the main chain only.
- **Block days are UTC days of the block's own timestamp**, which miners set and which is not
  monotonic; a block near midnight may sit in the day before its predecessor.
- **Five days of January 2009** (the 4th to the 8th) have no blocks, so no files.
- **Fees the source left out.** On 2026-06-24, 07-02, 08-16 and 08-24 the source has a NULL
  `fee` on a few thousand ordinary transactions each (23,813 in all, each day's written in one
  burst), though their `input_value` is there. The loader fills in `input_value - output_value`,
  which is what the source's fee equals, to the satoshi, for every other ordinary transaction of
  those days.

## How it is loaded

The writer reads the Parquet straight from S3 with `s3(..., NOSIGN)`; nothing touches local disk.
A unit of work is one table and a run of consecutive days (up to 16 GB of Parquet or 92 days),
inserted into a staging table of its own, compacted, checked day by day against the source's own
counts (Parquet row counts; `input_count` / `output_count` sums for inputs and outputs), recorded
in `bitcoin_days`, and only then moved into the table. The ledger row names the staging table, so
a run that dies between the record and the move finishes the move next time, and one that dies
before the record drops the half-built table: nothing is loaded twice, nothing recorded is
missing. `lib.sh` has the details and the source's traps.

Each run lists the whole archive (about 13,000 objects, under a minute) and loads every complete
day whose file names, sizes and ETags differ from the ledger's: new days, days delivered late -
2026-04-20 to 2026-05-24 all arrived on 2026-05-26 - and days rewritten later (2026-09-16 three
weeks on). The tables are ReplacingMergeTree on their keys, so a reloaded day replaces rather than
adds; until the background merge, it is counted twice and `FINAL` is exact.

The day in progress is never loaded: AWS writes one file per block as blocks arrive and replaces
them with the day's file around 00:35 UTC, and a day is pending only once it holds no per-block
file.

Full load: about 2.0 TiB read at two units at a time; each table reads only its own columns, so
the four tables together read the files about once, and every unit is written twice (insert, then
the compaction before the move). An estimated 10-20 hours on the writer, depending on what else
it is doing. `BITCOIN_JOBS`, `BITCOIN_UNIT_BYTES`, `BITCOIN_THREADS` and `BITCOIN_MAX_MEMORY` tune it;
`BITCOIN_FROM`, `BITCOIN_TO` and `BITCOIN_TABLES` narrow a smoke test.

## Example queries

- [01](queries/01_the_chain_by_year.sql) the chain by year: blocks, transactions, fullness, fees and their share of the reward
- [02](queries/02_balance_of_an_address.sql) the balance and yearly history of one address
- [03](queries/03_follow_the_money.sql) where the 10,000 BTC of the 2010 pizza went next
- [04](queries/04_op_return_messages.sql) text written into the chain with OP_RETURN
- [05](queries/05_script_types_over_time.sql) how coins were locked, year by year: P2PK to Taproot
