# Compact snapshots for `plain_rewritable`

Enabled on the writer 2026-10-24, ClickHouse 26.11 ([PR #121431](https://github.com/ClickHouse/ClickHouse/pull/121431)).

## What it changes

Initialising a `plain_rewritable` disk used to list `__meta`, read a `prefix.path` per directory
and list every directory — tens of thousands of requests before a reader could answer anything,
even for a single table. The writer now serializes the whole directory map to
`__meta/snapshot.bin` (ZSTD, versioned), and a read-only disk pointing at the same prefix reads
only that: a `HEAD`, plus a `GET` when the ETag moved. If the file is absent or unreadable the
reader falls back to listing, so it is a pure optimisation.

The writer never reads it back. It lists the object storage on startup as before and only
produces the file, so nothing here depends on the snapshot being correct for the writer to work.

## Measured on the published bucket

Attach one published table with the inline disk its `.sql` carries, then count it:

| Dataset | Without snapshot | With snapshot |
|---|---|---|
| `cve` (6 tables, many parts) | 5.7 s | **0.46 s** |
| `elevation` | 2.9 s | 1.3 s |
| `wspr_spots` (11.4 bn rows) | 2.5 s | 1.1 s |

The gain tracks the number of directories, not the data size — which is why `cve` beats
`wspr_spots` by a wide margin.

## Configuration

`metadata_snapshot_enabled` defaults to on, so `lib/writer-disks.sh` only sets the delay:

```yaml
metadata_snapshot_write_delay_ms: 60000
```

The default is 1000 ms. That suits a small disk and not these: the snapshot covers the **whole
disk**, so each rewrite costs the size of the entire state, and a populate commits continuously
for hours. A minute of staleness costs a reader nothing — readers already work on a delayed state
bounded by `refresh_parts_interval`, which is 60 s at its shortest in this collection and a day
for most tables.

One snapshot per disk, and there is one disk per dataset: 136 files under
`data/<dataset>/__meta/snapshot.bin`, covering all 512 tables. Sizes run from 610 bytes
(`monitoring`) to 1.1 MB (`spot_prices`).

## Checking it

```sql
SELECT event, value FROM system.events WHERE event LIKE '%PlainRewritableSnapshot%';
```

`DiskPlainRewritableSnapshotWritten` on the writer, `DiskPlainRewritableSnapshotRead` on a reader.
A refresh that finds the snapshot unchanged does not read it and is not counted.

## The CDN cached it, and that stopped the feature working

`snapshot.bin` is the **first mutable object** the public bucket has ever had outside `db/`. The
Cloudflare worker in front of `data.clickhouse.com` was written when "everything except `db/` is
immutable" was true, so it gave the snapshot `TTL_IMMUTABLE` — one year — and caches **each byte
range separately** (its cache key is the URL with the exact `Range` appended).

After a rewrite a reader therefore got some ranges from the old version and some from the new, the
ETags disagreed, and ClickHouse rejected the whole file:

```
Cannot read the snapshot file 'data/spot_prices/__meta/snapshot.bin', the state will be loaded by
listing the object storage: Code: 1009. DB::Exception: S3 object ... was replaced during read
(etag changed from "b4e0bbaf..." to "1ce49755...")
```

The fallback is correct, which is why it is easy to miss — it is simply the whole cost the snapshot
exists to avoid, and no faster than before the upgrade.

**A short TTL does not fix this, and that is the part worth remembering.** `cachePolicy` gates the
cache *lookup*, not just the store:

```js
if (policy) { const hit = await cache.match(cacheKey); if (hit) return fromCacheEntry(hit); }
```

Any non-null policy keeps serving whatever is already stored, and the entries written under the
one-year TTL would have been served until 2027. Even with those purged, the mixed-range race
returns on every rewrite. The fix is to return **null** for `*/__meta/snapshot.bin`, which skips
the lookup: it takes effect immediately, needs no cache purge, and cannot race. The cost is about
a megabyte on a cold attach — readers `HEAD` the snapshot per refresh and only `GET` the body when
the ETag moved.

Deployed 2026-10-24. Measured through `data.clickhouse.com`, attaching one table and counting it:

| | `S3ListObjects` | `S3GetObject` | elapsed |
|---|---|---|---|
| before | 716 | 5,856 | 7.6 s |
| after | **1** | **12** | **0.81 s** |

and across datasets afterwards, all with `DiskPlainRewritableSnapshotRead = 1`: `spot_prices`
0.95 s, `cve` 0.74 s, `elevation` 1.03 s, `wspr_spots` 0.74 s, `eurosat` 1.96 s.

Symptom to recognise if it regresses: `DiskPlainRewritableSnapshotRead` stays at 0 for a prefix
that definitely has a `snapshot.bin`. Confirm with `--send_logs_level=trace` and grep for
`Cannot read the snapshot`. `/home/ubuntu/verify-snapshot.sh` does this check.

**The general rule:** anything written more than once needs its own line in `cachePolicy`, and
verifying a storage change against the writer proves nothing about what readers get — check
through `data.clickhouse.com`, the only path that exercises the cache.
