# `refresh_parts_interval` refreshes the disk metadata and the part list in one pass, but only ever adds parts

## Summary

A `MergeTree` table whose disks are all read-only refreshes itself on `refresh_parts_interval`.
`MergeTreeData::refreshDataPartsOnce` does two things in that one pass:

1. `disk->refresh(interval)` — reloads the disk's metadata. On a `plain_rewritable` disk this
   replaces the in-memory directory map, and directories that no longer exist in object storage
   are dropped from it.
2. a re-scan of the data directory, which **adds** parts that appeared and never retires parts
   that disappeared.

The two halves disagree in the direction that breaks reads. Step 1 can remove the directory
behind a part while step 2 leaves that part `Active` in `data_parts_by_info`. The table is then
permanently broken: every query that opens a column file on that part fails with

```
Code: 107. DB::Exception: File store/<prefix>/<uuid>/<part>/<column>.cmrk2 does not exist:
(while reading column <column>): While executing MergeTreeSelect(...). (FILE_DOESNT_EXIST)
```

and no later refresh repairs it, because refreshing is exactly what caused it. Only a reload of
the table — a server restart, or `DETACH`/`ATTACH TABLE` — clears it.

The function's own comment states the add-only behaviour as a known property
([`MergeTreeData.cpp:3955`](https://github.com/ClickHouse/ClickHouse/blob/master/src/Storages/MergeTree/MergeTreeData.cpp#L3955)):

> Re-scan the data directory once: reload disk metadata and add parts that appeared since the
> last scan (**it does not detect parts that vanished from disk**; `grabOldParts` only cleans up
> parts already marked outdated).

That is harmless on its own. It stops being harmless because the same function, four lines later,
is what makes those parts vanish from the reader's point of view.

## Why it is Code 107 and not an S3 error

This matters for diagnosis, because the two look like the same problem and are not.

On a read-only `plain_rewritable` disk the layout lives in an `InMemoryDirectoryPathMap` inside
`MetadataStorageFromPlainRewritableObjectStorage`, loaded from a single object
(`<prefix>/__meta/snapshot.bin`) written by the disk that owns the data. When a part's directory
is absent from that map, `getDirectoryRemoteInfo` returns nothing and the metadata storage throws
`FILE_DOESNT_EXIST` **before any request leaves the process**.

So:

- **Map stale, part list current** — the map still names a directory whose blobs are gone. Reads
  reach object storage and fail with `NoSuchKey`. This is the failure mode people expect, and it
  is what `old_parts_lifetime` is designed to prevent.
- **Map current, part list stale** — this issue. No request is made at all, and the error is a
  local `Code: 107`.

A `Code: 107` naming a part that the writer removed cleanly, on a reader that has been refreshing
happily, is the signature of the second case.

`SELECT count()` does not show it. Counts are answered from part metadata and never open a file,
so the table reports its (stale, too large) row count cheerfully and fails only when somebody
selects a column. Through an HTTP client the response is a truncated stream, which in a browser
surfaces as `TypeError: network error` and nothing more.

## How we hit it

We publish ~180 public datasets as `MergeTree` tables on a Cloudflare R2 `plain_rewritable` disk.
A second ClickHouse attaches them read-only and anonymously and serves a website from them. Every
table sets `refresh_parts_interval` so the public copy follows the writer without a restart.

On 2026-11-18 one dataset was rebuilt on the writer. From the writer's `system.part_log` and log,
in one table (`pubchem_compounds`, 124,863,650 rows, 8 parts):

| time (UTC) | event |
|---|---|
| 05:41:27 | `ALTER TABLE ... REPLACE PARTITION ID 'all' FROM ...` — the rebuild swaps in new parts |
| 05:41:37 | `NewPart all_170_170_3` |
| 05:46:26 | `Skipped 1 old parts, found 8 old parts to remove. Parts: [all_1_1_1_168, all_2_2_1_168, ...]` |
| 05:46:36 | `RemovePart all_1_1_1_168`, `all_2_2_1_168`, … — directories gone from object storage |
| 06:16:36 | the writer rewrites `__meta/snapshot.bin` without those directories |
| — | the reader's `disk->refresh()` applies the new snapshot; its part list still holds the old parts |
| 22:20:52 | first `Code: 107 ... all_2_2_1_168/cid.cmrk2 does not exist`, then on every query |

The reader had been up and refreshing throughout. It stayed broken until it was restarted; the
restart rebuilt the map and the part list from the same snapshot and the table read correctly
again.

This is not confined to one table. Comparing active part names between writer and reader thirty
minutes after that restart, 24 of 646 tables already held at least one part the writer no longer
has. They all still read — their directories survive `old_parts_lifetime` — but each becomes a
`Code: 107` the moment its directory leaves the snapshot. Checking with `count()` would have
reported all 24 as healthy; a column read is needed to tell.

## Reproduction

The shape is: one writer on a `plain_rewritable` disk, one reader attached to the same prefix
with `readonly = true`, and a part removed from object storage between two of the reader's
refreshes.

```sql
-- writer
CREATE TABLE t (k UInt32, v String) ENGINE = MergeTree ORDER BY k
SETTINGS disk = 'r2_rw';
INSERT INTO t SELECT number, toString(number) FROM numbers(1000000);

-- reader (readonly = true on the same endpoint)
ATTACH TABLE t (k UInt32, v String) ENGINE = MergeTree ORDER BY k
SETTINGS disk = disk(type = 's3_plain_rewritable', endpoint = '...',
                     no_sign_request = true, readonly = true),
         refresh_parts_interval = 5;
SELECT sum(k) FROM t;                       -- reader loads the part, map and list agree
```

Then on the writer, replace the data in a way that removes the old parts promptly — the rebuild
below is what we do, and `TRUNCATE` works too (see "Related" below for why both are prompt):

```sql
-- writer
CREATE TABLE t_staging AS t;
INSERT INTO t_staging SELECT number, toString(number) FROM numbers(1000000, 1000000);
ALTER TABLE t REPLACE PARTITION ID 'all' FROM t_staging;
DROP TABLE t_staging;
```

Wait for the writer to remove the superseded parts and rewrite `__meta/snapshot.bin`, then on the
reader, after at least one `refresh_parts_interval`:

```sql
SELECT count() FROM t;                      -- succeeds, and reports the pre-rebuild count
SELECT sum(k) FROM t;                       -- Code: 107 ... does not exist
```

`system.parts` on the reader still lists the removed part as active. It stays that way: the
refresh task keeps running and never retires it.

Neither `SYSTEM DROP DISK METADATA CACHE '<disk>'` nor `SYSTEM RESTART DISK '<disk>'` recovers the
table. Both rebuild the disk's map, which was never the stale half, and `SYSTEM RESTART DISK` goes
through the same one-directional `refreshDataPartsOnce`. `DETACH TABLE` + `ATTACH TABLE`, or a
server restart, does recover it.

## Proposal

The refresh knows which directories it just dropped, so the information needed is already on hand
at the point where it is lost.

1. **Retire parts whose directory the refresh no longer sees.** In `refreshDataPartsOnce`, after
   `disk->refresh()` and the directory scan, any `Active` part not present in the scan should be
   moved to `Outdated` under the parts lock. The scan result is already materialised as
   `parts_to_load`, so this is a set difference against `data_parts_by_info` rather than new I/O.
   This also fixes a second, quieter problem: a reader that *does* pick up a covering part while
   keeping the covered one would double-count, and today nothing prevents that.

2. **Failing that, do not let a refresh widen the gap.** If retiring parts is considered unsafe
   on a read-only replica, the metadata refresh could keep a directory in the map for as long as
   any loaded part refers to it. The read would then fail against object storage — recoverable,
   and covered by `old_parts_lifetime` — instead of failing locally and permanently.

3. **Separately, make the failure self-healing.** A part that fails to open because its directory
   is gone is, on a read-only disk, always a part that has been superseded. Treating
   `FILE_DOESNT_EXIST` from the metadata storage as "retire this part and retry the query" would
   turn a permanent outage into one failed query.

(1) is the one that matters; it is a small change at the place where the two states are already
both in scope.

## Related, possibly a separate issue: `REPLACE PARTITION` ignores `old_parts_lifetime`

The grace period that is supposed to make a delayed reader safe did not apply here, which is what
turned a 24-hour window into a five-minute one.

With `old_parts_lifetime: 86400` set in the server config and no table-level override, the parts
superseded by `REPLACE PARTITION` at 05:41:27 were removed at 05:46:26 — 299 seconds later:

```
2026.11.18 05:41:27 <Debug> datasets.pubchem_compounds: StorageMergeTree::replacePartitionFrom
                            source_table: 098fcba9-..., replace: true
2026.11.18 05:46:26 <Trace> datasets.pubchem_compounds: Skipped 1 old parts, found 8 old parts to
                            remove. Parts: [all_1_1_1_168, all_2_2_1_168, ...]
2026.11.18 05:46:26 <Debug> datasets.pubchem_compounds: Removing 8 parts from filesystem (serially)
```

The contrast is visible in the same table's history. A mutation of the same parts finished
2026-11-16 03:17:20, and the parts it superseded were removed 2026-11-17 03:21:29 — a day later,
as configured. So the retention machinery works; `REPLACE PARTITION` bypasses it, exactly as
`TRUNCATE` does (reported separately in
`docs/issue-truncate-ignores-old-parts-lifetime.md`). The two are probably one fix.

Fixing this alone would not close the issue above — it would only make the window longer and the
failure rarer, which is arguably worse, since the breakage would then appear a day after the
change that caused it.

## Environment

- Writer: ClickHouse 26.11.1.705, standalone, no replication, `plain_rewritable` on Cloudflare R2
- Reader: ClickHouse 26.11.1.705 at the time of the failure; the same code path is present in
  26.11.1.2457 and in master as of 2026-11-19
  (`MergeTreeData.cpp:3955` onwards,
  `src/Disks/DiskObjectStorage/MetadataStorages/PlainRewritable/MetadataStorageFromPlainRewritableObjectStorage.cpp`)
- Linux aarch64
- `refresh_parts_interval` set per table (21600 for the table above); the server default of 0
  disables the refresh entirely, so this is only reachable with it set
