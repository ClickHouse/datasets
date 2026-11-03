# TRUNCATE removes parts immediately, ignoring `old_parts_lifetime`

## Summary

`old_parts_lifetime` keeps outdated parts on disk after a merge so that queries which already
started — or readers that hold a slightly stale part list — can still read them. `TRUNCATE TABLE`
does not honour it: the truncated parts are deleted from the filesystem in the same instant,
and so is the empty part that replaces them.

For a normal single-node setup this is invisible. For a table published to object storage and
read by other servers over `s3_plain_rewritable` with `readonly = true`, it is the difference
between a seamless refresh and every reader failing with `NOT_FOUND_EXPECTED_DATA_PART` /
`Code: 107 ... data.bin does not exist` until it happens to re-list.

Please make the grace period apply to `TRUNCATE` as well, or add a setting to opt into it.

## Reproduction

ClickHouse 26.11, default standalone server, local disk — object storage is not needed to see it.

```sql
CREATE TABLE ep (k UInt32) ENGINE = MergeTree ORDER BY k
SETTINGS old_parts_lifetime = 86400;        -- 24 hours

INSERT INTO ep SELECT number FROM numbers(100);
SELECT name, rows, active FROM system.parts WHERE table = 'ep';
```

```
┌─name──────┬─rows─┬─active─┐
│ all_1_1_0 │  100 │      1 │
└───────────┴──────┴────────┘
```

```sql
TRUNCATE TABLE ep;
SELECT name, rows, active FROM system.parts WHERE table = 'ep';
```

```
┌─name──────┬─rows─┬─active─┐
│ all_1_1_1 │    0 │      0 │     -- the empty replacement part, already being dropped
└───────────┴──────┴────────┘
```

`all_1_1_0` is gone — from `system.parts` and from the filesystem — a few milliseconds after a
statement on a table configured to keep outdated parts for a day. On disk:

```
$ ls /var/lib/clickhouse/store/722/7221f140-.../
all_1_1_1
detached
format_version.txt
```

### Server log

```
Renaming temporary part tmp_empty_all_1_1_1 to all_1_1_1 with tid (1, 1, ...).
Removed 1 parts out of the 1 selected by covering them with empty 1 parts.
Truncated table with 1 parts by replacing them with new empty 1 parts.
Skipped 0 old parts, found 1 old parts to remove. Parts: [all_1_1_0]
Removing 1 parts from filesystem (serially): Parts: [all_1_1_0]
Removing 1 parts from memory: Parts: [all_1_1_0]
Removed 1 old parts
Will drop empty part all_1_1_1
```

`Skipped 0 old parts` is the tell: the part is 40 ms old against a 24-hour lifetime, so the age
check cannot have been applied. This looks like the `clearOldPartsFromFilesystem(/* force */ true)`
that `StorageMergeTree::truncate` performs after `replaceWithEmptyPart`, plus the separate
immediate drop of the empty part itself.

### The contrast — a merge on the same settings does honour it

Same table settings, same server, the only difference being how the parts became outdated:

```sql
CREATE TABLE mp (k UInt32) ENGINE = MergeTree ORDER BY k
SETTINGS old_parts_lifetime = 86400;
INSERT INTO mp SELECT number FROM numbers(100);
INSERT INTO mp SELECT number FROM numbers(100, 100);
OPTIMIZE TABLE mp FINAL;
SELECT name, rows, active FROM system.parts WHERE table = 'mp';
```

```
┌─name──────┬─rows─┬─active─┐
│ all_1_1_0 │  100 │      0 │   <- kept, as documented
│ all_1_2_1 │  200 │      1 │
│ all_2_2_0 │  100 │      0 │   <- kept, as documented
└───────────┴──────┴────────┘
```

So the retention machinery works; `TRUNCATE` simply bypasses it.

## Why it matters

We publish ~140 public datasets as MergeTree tables on a Cloudflare R2 `plain_rewritable` disk
(`data.clickhouse.com`). Anyone can attach the database read-only and anonymously:

```sql
ATTACH DATABASE datasets UUID '...' ENGINE = Atomic
SETTINGS disk = disk(type = 's3_plain_rewritable',
                     endpoint = 'https://data.clickhouse.com/public-datasets/db/',
                     no_sign_request = true, readonly = true);
```

A reader of such a disk does not see writes as they happen. It refreshes its part list on
`refresh_parts_interval`, so between the writer committing and the reader noticing there is a
window in which the reader's in-memory part list names parts the writer has already superseded.
`old_parts_lifetime` is exactly the mechanism that makes this safe — a 24-hour value means a
reader can be a day out of date and still read successfully.

`TRUNCATE` punches through that. Our metadata tables are rebuilt with `TRUNCATE` + `INSERT`, and
every rebuild produced this on every reader, for every page, until the next refresh:

```
Code: 107. DB::Exception: File store/724/72452724-.../all_2_2_1/data.bin does not exist
```

The data was never at risk — but every reader in the world serving that table returned an error
for the length of the refresh interval. The workaround is to stop using `TRUNCATE` at all and
instead `INSERT` into a staging table and swap, which is a lot of machinery to avoid one statement.

The same shape applies to anyone using `plain_rewritable` or any other publish-once-read-many
layout: zero-copy replicas, S3-backed tables read by a second cluster, or a reader fleet behind
a CDN where the object may still be cached under its old name.

## Proposal

Any of these would solve it; the first is the most obviously correct.

1. **Make `TRUNCATE` respect `old_parts_lifetime`.** Drop the `force` from the cleanup it
   triggers, and let the parts age out through the normal path like merge sources do. The empty
   replacement part is what makes the table read as empty, so correctness does not depend on the
   old parts disappearing at once.

2. **Make it a setting**, for those who truncate to reclaim space promptly and would regret (1):
   something like `truncate_removes_parts_immediately`, or honouring a per-statement
   `SETTINGS old_parts_lifetime = ...` on the `TRUNCATE` itself.

3. **Separately, give empty parts a lifetime.** `Will drop empty part` also fires immediately and
   unconditionally. An empty part costs nothing to keep, and a reader that still has it in its
   list will read zero rows instead of failing. A `empty_parts_lifetime` defaulting to the current
   behaviour, or simply folding empty parts into `old_parts_lifetime`, closes the second half of
   the window.

If only one of these lands, (1) is the one that matters — it is the deletion of the *data* part,
not of the empty marker, that makes readers fail.

## Environment

- ClickHouse 26.11 (built from master, includes the `plain_rewritable` compact snapshots PR)
- Linux x86-64, standalone server, no replication
- Observed both on a local `MergeTree` (the reproduction above) and on `s3_plain_rewritable`
  backed by Cloudflare R2
