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
- **Parallelism — tried, and it cannot be done from this side.** See below.

## Why the statements cannot simply be run in parallel

They are independent statements, so sharding `publish.sql` across four `clickhouse local`
processes is the obvious move, and it is fast: 26 tables took **2m29s serially and 40.7s in
four shards**, a 3.7x speedup.

It is also silently wrong. A cold anonymous reader attached to the result saw **7 tables of
26**. The cause is not a snapshot race and deleting `__meta/snapshot.bin` does not fix it
(6 tables after that). It is structural:

```
prlxelarylicbuitilarropjjhqsllom    7 files
fdhgmirbajlqjluewtqiopyphvfsmgbp    7 files
nzrayojejsbkqptaobwctuosapmzkblg    6 files
venulbpjgvozyzjnagfjizukbnwaypdf    6 files
```

Four physical directories for one logical one. `plain_rewritable` names each directory with a
random string recorded in the path map, and each shard executed `CREATE DATABASE IF NOT
EXISTS` against an empty prefix, so each invented its own name for `store/<uuid>/`. The path
map can only point the logical directory at one of them; the other three become orphans and
their tables vanish.

Pre-creating the database so the shards find an existing directory does not work either. A
fresh `clickhouse local` pointed at a database that already has tables in the bucket tries to
load them and fails before it reaches its own statements:

```
Code: 49. Cannot find UUID mapping for 5a637b12-...: Cannot parse definition from
metadata file store/e05/e053c139-.../monitoring.sql. (LOGICAL_ERROR)
```

because the inline disks those published definitions name are not in the shard's
configuration. Clearing `db/` first — which is what the publish does — is precisely what makes
the single-process version work.

So parallelism has to come from inside one process. A temporary `clickhouse-server` instead
of `clickhouse local` does exactly that — it creates the directory once, owns the path map,
and unlike `clickhouse local` accepts concurrent connections. It is correct: the same 26
tables came out as 26 files in one directory and a cold reader saw all of them.

**It is also not faster, and on the full collection it is slower.** Three complete 577-table
publishes, same script, same day:

| | publishing phase |
|---|---|
| one `clickhouse local`, serial | **27m53s** |
| temporary server, 8 connections | 29m55s |
| temporary server, 8 connections, `enable_hard_links: 0` on `db/` | 33m43s |

Eight server threads were demonstrably busy at once, so the statements really were
concurrent. Each one had simply become about ten times slower. Reverted; the repository runs
the serial version.

A caveat on those three numbers: they ran hours apart on a machine carrying six or seven
backfills at varying intensity, so the differences between them are within the noise of the
load. The controlled measurement — 26 tables, eight connections, same minute — is the one to
trust, and it says the lock is real: 2m29s serial, 1m48s with hard links, 1m00s without.

Why concurrency does not pay is `docs/issue-plain-rewritable-parent-directory-lock.md`: with
`enable_hard_links` on, every metadata write adds its parent directory to the transaction's
affected paths, and a parent conflicts with every sibling. Turning that off for `db/` helps
on a fresh prefix and did nothing here, which is an effect that document records as
unexplained.

## Measuring it again

The trace log is deleted by the script's `trap` on exit, so copy it before the process ends,
or re-run with the `work` directory pinned. The counts above came from
`grep -c 'WriteBufferFromS3: Close' publish.log` and friends while the run was still going.
