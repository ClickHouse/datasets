# Why publishing takes half an hour to write a few hundred small files

`lib/publish.sh` writes one `ATTACH TABLE` statement per table into `db/`. That is 575 objects
of a few hundred bytes each, and it takes about thirty minutes. Measured 2026-11-08.

## It is not one PUT per table

On object storage a rename is not a rename. ClickHouse writes each definition the way it
writes any file it needs to appear atomically:

```
PUT         db/<hash>/peeringdb_ix_prefixes.sql.tmp
CopyObject  db/<hash>/peeringdb_ix_prefixes.sql.tmp -> .sql
DELETE      db/<hash>/peeringdb_ix_prefixes.sql.tmp
```

plus the `plain_rewritable` path-map entry for the directory, a `__removed.*` tombstone, and
the version metadata. Counted nineteen minutes into one run: **764 object writes, 761 copy
operations and 1,928 deletes** — about six R2 round trips per table, issued one at a time.

At R2's latency for a mutating request that is most of the half hour, and none of it is
bytes. The collection's actual data is untouched: publishing describes tables, it never
moves them.

## What was pure waste, and is now fixed

The throwaway `clickhouse local` that runs those statements was handed the writer's *entire*
storage configuration — 153 credentialed `plain_rewritable` disks, one per dataset — when the
only one it ever references is `datasets_db`. The script said so in a comment and generated
them all anyway.

ClickHouse instantiates every declared disk at startup, before it reads a query, and
instantiating a `plain_rewritable` disk enumerates the path map of its whole prefix. So a run
publishing three datasets was enumerating the other 148, including whichever backfill happened
to be writing at the time:

```
MetadataStorageFromPlainObjectStorage: Listed metadata for 69821 directories
  (listed by prefix shards, files listed for the whole disk at once)   <- data/hansard/
```

Hansard was mid-load and had tens of thousands of small objects. It was not being published.

Same binary, same minute, `clickhouse local ... --query "SELECT 1"`:

| configuration | time |
|---|---|
| all 153 disks | **5 min 43 s** |
| `--db-only` (one disk) | **0.897 s** |

`lib/writer-disks.sh --db-only` now exists and `lib/publish.sh` uses it. One path-map listing
per run, of five directories, instead of 150 listings totalling hundreds of thousands.

## What is left

A publish is still about 28 minutes, because the per-table round trips above are the real
cost and they are serial. The levers, none of them taken yet:

- **Do not rebuild what has not changed.** The script clears `db/` and writes all 575
  definitions every time, by design — "rebuilt from scratch every time, so it always matches
  this repository exactly". Diffing against what is already published and writing only the
  changed definitions would make the common case a handful of objects. The reason to be
  careful is the one in the script's header: a partial publish that drops tables is much worse
  than a slow one.
- **Parallelism.** The statements are independent. `clickhouse local` runs them in one
  session, serially.

## Measuring it again

The trace log is deleted by the script's `trap` on exit, so copy it before the process ends,
or re-run with the `work` directory pinned. The counts above came from
`grep -c 'WriteBufferFromS3: Close' publish.log` and friends while the run was still going.
