# REPLACE / DROP PARTITION remove parts immediately, ignoring `old_parts_lifetime`

## Summary

`old_parts_lifetime` keeps outdated parts on disk so that running queries, and readers that hold
a slightly stale part list, can still read them. Since 26.12 `TRUNCATE` honours it too
(`truncate_removes_parts_immediately`, default `false`; see
[issue-truncate-ignores-old-parts-lifetime.md](issue-truncate-ignores-old-parts-lifetime.md)).

The partition-level operations still do not. `ALTER TABLE ... REPLACE PARTITION`, `DROP PARTITION`
and `DROP PART` mark the parts they remove with `remove_time = 0`. The next cleanup deletes them,
within seconds, whatever the table's `old_parts_lifetime` is. Worse, any parts in the range that a
merge had already outdated (and that were waiting out their lifetime correctly) get reset to 0 as
well.

The request is to extend the TRUNCATE change to the drop-range operations: by default, keep the
removed parts for `old_parts_lifetime`, with a setting to opt back into immediate removal.

## Reproduction

ClickHouse 26.12.1.1286 (official build), `clickhouse local`, local disk. Object storage is not
needed. A short cleanup period makes the effect visible within seconds; on a server with default
cleanup settings the same thing happens within about 30 s.

```sql
CREATE DATABASE t ENGINE = Atomic; USE t;
-- every table below:
-- SETTINGS old_parts_lifetime = 86400, cleanup_delay_period = 1,
--          max_cleanup_delay_period = 1, cleanup_delay_period_random_add = 0

-- mp: two parts merged by OPTIMIZE FINAL                  (control)
-- rp: one part, then REPLACE PARTITION tuple() FROM rp_staging
-- mr: two parts merged by OPTIMIZE FINAL, then REPLACE PARTITION FROM mr_staging
-- tp: one part, then TRUNCATE                              (26.12 behaviour, control)

SELECT table, name, rows, active, remove_time FROM system.parts
WHERE database = 't' ORDER BY table, name;
```

Immediately after the statements:

```
┌─table─┬─name──────┬─rows─┬─active─┬─────────remove_time─┐
│ mp    │ all_1_1_0 │  100 │      0 │ 2026-12-03 02:42:00 │   merge: kept for 24 h
│ mp    │ all_1_2_1 │  200 │      1 │ 1970-01-01 00:00:00 │
│ mp    │ all_2_2_0 │  100 │      0 │ 2026-12-03 02:42:00 │
│ mr    │ all_1_1_0 │  100 │      0 │ 1970-01-01 00:00:00 │   merge-outdated, then reset to 0
│ mr    │ all_1_2_1 │  200 │      0 │ 1970-01-01 00:00:00 │   replaced: 0
│ mr    │ all_1_3_2 │    0 │      0 │ 1970-01-01 00:00:00 │   empty covering part: 0
│ mr    │ all_2_2_0 │  100 │      0 │ 1970-01-01 00:00:00 │   merge-outdated, then reset to 0
│ mr    │ all_4_4_0 │  300 │      1 │ 1970-01-01 00:00:00 │
│ rp    │ all_1_1_0 │  100 │      0 │ 1970-01-01 00:00:00 │   replaced: 0
│ rp    │ all_1_2_1 │    0 │      0 │ 1970-01-01 00:00:00 │   empty covering part: 0
│ rp    │ all_3_3_0 │  200 │      1 │ 1970-01-01 00:00:00 │
│ tp    │ all_1_1_0 │  100 │      0 │ 2026-12-03 02:42:00 │   TRUNCATE: kept for 24 h
│ tp    │ all_1_1_1 │    0 │      0 │ 2026-12-03 02:42:00 │
└───────┴───────────┴──────┴────────┴─────────────────────┘
```

Nine seconds later:

```
┌─table─┬─name──────┬─rows─┬─active─┬─────────remove_time─┐
│ mp    │ all_1_1_0 │  100 │      0 │ 2026-12-03 02:42:00 │
│ mp    │ all_1_2_1 │  200 │      1 │ 1970-01-01 00:00:00 │
│ mp    │ all_2_2_0 │  100 │      0 │ 2026-12-03 02:42:00 │
│ mr    │ all_4_4_0 │  300 │      1 │ 1970-01-01 00:00:00 │   everything else gone
│ rp    │ all_3_3_0 │  200 │      1 │ 1970-01-01 00:00:00 │   everything else gone
│ tp    │ all_1_1_0 │  100 │      0 │ 2026-12-03 02:42:00 │
│ tp    │ all_1_1_1 │    0 │      0 │ 2026-12-03 02:42:00 │
└───────┴───────────┴──────┴────────┴─────────────────────┘
```

`ALTER TABLE dp DROP PARTITION tuple()` on a one-part table is faster still. `all_1_1_0` is gone
from `system.parts` and from the filesystem by the time the statement returns, because
`dropPartition` calls `clearOldPartsFromFilesystem()` itself.

## Where in the code

ClickHouse master at `8e91ea0562a0`:

- `MergeTreeData::removePartsFromWorkingSet` (`MergeTreeData.cpp` ~8748):
  `remove_time = clear_without_timeout ? 0 : time(nullptr)`. With `clear_without_timeout`, parts
  that are already Outdated are overwritten too (`if (Active || clear_without_timeout)`).
- `MergeTreeData::removePartsInRangeFromWorkingSetAndGetPartsToRemoveFromZooKeeper` (~8942):
  `bool clear_without_timeout = true;` is hardcoded. Then the empty covering part
  (`remove_time.store(0)`, ~9066) and every inactive part inside the drop range (~9081) are also
  set to 0. REPLACE PARTITION reaches this through `removePartsInRangeFromWorkingSet`
  (`StorageMergeTree.cpp` ~4570).
- `StorageMergeTree::dropPartition`: the transactional path passes `true` directly (~4163). The
  non-transactional path passes `/*remove_covered_parts_immediately=*/ true` to
  `renameAndCommitEmptyParts` (~4197), then calls `clearOldPartsFromFilesystem()` (~4211).
- `StorageMergeTree::dropPart`: same hardcoded `true` (~4072).
- For comparison, `StorageMergeTree::truncate` (~3971) reads
  `Setting::truncate_removes_parts_immediately` and passes it to the same two places.
- `StorageReplicatedMergeTree` uses
  `removePartsInRangeFromWorkingSetAndGetPartsToRemoveFromZooKeeper` for DROP / REPLACE / MOVE
  PARTITION and for replicated `DROP_RANGE` / `REPLACE_RANGE` entries (~3187, 3328, 3688, 10489,
  10791).

## Why it matters

We publish ~140 public datasets as MergeTree tables on an `s3_plain_rewritable` disk on
Cloudflare R2 (`data.clickhouse.com`). A separate read-only server attaches them and serves a
public website. The reader refreshes its part list every `refresh_parts_interval`, or loads it
lazily on first query from a cached directory listing. Between a write and that refresh, the
reader's part list names parts the writer has already superseded. `old_parts_lifetime = 86400`
on the writer is what is supposed to make this safe.

Many of our tables are rebuilt daily the standard atomic way: load into a staging table, then
`ALTER TABLE t REPLACE PARTITION ... FROM t_staging` (or `DROP PARTITION` + `MOVE PARTITION`).
On 2026-12-03, from the writer's `system.part_log`:

```
2026-12-03 01:16:57  NewPart     all_173_173_0   <- REPLACE PARTITION from staging
2026-12-03 01:17:02  RemovePart  all_171_171_0   <- 5 seconds later
2026-12-03 01:22:08  RemovePart  all_171_172_1   <- the empty covering part
```

The same sequence appears every day. For about an hour after each rebuild
(`refresh_parts_interval = 3600` on that table), every query on the reader failed:

```
Code: 107. DB::Exception: File store/db2/db226b40-.../all_171_171_0/primary.idx does not exist.
(FILE_DOESNT_EXIST) (version 26.12.1.1286 (official build))
```

The data was never at risk; the reader was just asking for a part that had been deleted one hour
early instead of one day late. This affects any publish-once-read-many layout:
`plain_rewritable` readers, zero-copy replicas, a second cluster reading the same bucket, and also
long-running queries on the writer itself that started before the REPLACE.

## Proposal

Do for the drop-range operations what 26.12 did for TRUNCATE.

1. **Honour `old_parts_lifetime` for REPLACE PARTITION, DROP PARTITION, DROP PART and MOVE
   PARTITION (source side).** Pass `clear_without_timeout = false` in these paths, and stop
   zeroing `remove_time` of parts in the range that are already Outdated. Correctness does not
   depend on the old parts disappearing: they are Outdated and covered, so no query plans them.

2. **Gate it with a setting, consistent with TRUNCATE.** For example
   `drop_partition_removes_parts_immediately` (or one setting covering TRUNCATE and the
   drop-range operations together). Default `false`, with a `SettingsChangesHistory` entry as for
   `truncate_removes_parts_immediately`. Users who drop partitions to reclaim space right away
   set it to `true`. A MergeTree-level counterpart would also help: for publish-to-object-storage
   tables the requirement belongs to the table, not to each `ALTER` statement, and a single
   call site that forgets the query setting brings the failure back.

3. **Keep the empty covering part at least as long as the parts it covers.** This is the
   correctness point to watch. If the covering part (`all_1_2_1` in `rp`) is deleted first
   (today it gets `remove_time = 0`, and `clearEmptyParts` drops empty parts eagerly), a restart
   loads `all_1_1_0` from disk with nothing covering it, and the dropped data comes back as
   active. So the covering part needs the same `remove_time` as the covered parts, it must be
   removed no earlier than they are, and `clearEmptyParts` must skip covering parts while covered
   parts still exist. The TRUNCATE change already gets this right: in `tp` above both parts share
   one `remove_time`, and after a restart `all_1_1_0` reloads as inactive under `all_1_1_1`.
   A test should restart the server (`DETACH`/`ATTACH TABLE` is enough) between the REPLACE and
   the end of the lifetime, and check that the old rows do not reappear.

4. **ReplicatedMergeTree** can follow separately. There, the same function also decides which
   parts to remove from ZooKeeper, and the docs for `truncate_removes_parts_immediately` say
   replicated tables always remove at once. The non-replicated case is what blocks us.

Points for review:
- `DETACH PARTITION` clones the parts to `detached/` before removing them, so keeping the
  originals for the lifetime only costs disk space.
- Merges are stopped around the drop (`stopMergesAndWait`) to avoid reviving dropped data. Since
  the kept parts are Outdated, not Active, merge selection ignores them, but a test should cover
  a merge starting right after the REPLACE.
- Disk usage after `DROP PARTITION` goes down `old_parts_lifetime` later (480 s by default) under
  the new default. That is the same trade-off already accepted for TRUNCATE.

## Our workaround until then

Stop using DROP/REPLACE PARTITION for the swap. Instead, insert the new data, then remove the
old parts with something that outdates them through the normal path. For example,
`ALTER TABLE t DELETE WHERE _part IN (...)` is a mutation, writes empty result parts, and leaves
the old ones to age out with `old_parts_lifetime`. It works, but it is much more machinery than
one atomic `REPLACE PARTITION`.

## Environment

- ClickHouse 26.12.1.1286 (official build), Linux x86-64, standalone server, no replication.
- Seen in production on `s3_plain_rewritable` (Cloudflare R2) with a separate read-only reader.
  Reproduced on a local disk with `clickhouse local` (above).
