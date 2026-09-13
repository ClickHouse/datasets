# Large merges on object storage deadlock each other on the disk connection limit

A merge reading from an `s3_plain_rewritable` disk takes connections from the disk connection group and
holds them for its duration. There is no per-merge bound, so a few large merges together can reach
`disk_connections_hard_limit`. Once there, none of them can acquire the connections it needs to finish,
none releases what it already holds, and they sit at `progress = 0` indefinitely — while every other
user of that group, including unrelated queries and other datasets' scheduled work, fails with

```
Code: 762. DB::Exception: Cannot create new connection to <endpoint>:443,
hard limit 52000 for connections in group Disk is reached
```

Raising the limit does not help: the merges simply expand to fill it. Stopping merges on the one table
releases everything at once.

Observed on 26.9.1.1209 (so with [#119078](https://github.com/ClickHouse/ClickHouse/pull/119078)
included), writing to Cloudflare R2.

## What we see

Seven merges on one table, `bluesky_car_records` (101 active parts, 84 GiB, six columns):

| table | parts in merge | size | progress | elapsed |
|---|---|---|---|---|
| `bluesky_car_records` | 11 | 18.46 GiB | **0.00** | > 1 h |
| `bluesky_car_records` | 9 | 7.47 GiB | 0.04 | > 1 h |
| `bluesky_car_records` | 17 | 4.93 GiB | **0.00** | > 1 h |
| `bluesky_car_records` | 10 | 4.79 GiB | **0.00** | > 1 h |

They held **25,729 connections** between them — about 3,700 each — with `DiskConnectionsStored = 0`,
so none of it was the pool's idle cache. Progress did not move across repeated samples over an hour.

Meanwhile everything else on the server failed for want of a connection:

- the daily monitors of four unrelated datasets,
- `clickhouse_git`'s nightly update, on `ALTER TABLE ... REPLACE PARTITION`,
- `musicbrainz`'s weekly update, which died **half-way through reloading 38 tables** — leaving
  `artist` from the new export and `artist_credit_name` from the previous one, an internally
  inconsistent database that its own referential check then caught,
- a single `OPTIMIZE TABLE ... FINAL` on a 40 M-row table, which on its own reached the limit.

`SYSTEM STOP MERGES` on that one table took the group from **25,729 connections to 1** within ninety
seconds. With merges stopped, the same server then reloaded all 38 MusicBrainz tables — including a
40 M-row table and a 50 M-row one — using **no more than 7 connections at any point**.

That is the shape of the problem: the work that could not proceed needed almost nothing, and the work
that was blocking it was making no progress.

## What the connections actually do: held for the merge's lifetime, and accumulating

Sampling a running merge makes the mechanism clear. Three merges of ~1.7 GiB each, nothing else on the
server:

| | +0 s | +105 s |
|---|---|---|
| `DiskConnectionsTotal` | 35,702 | 37,049 |
| `DiskConnectionsStored` | **0** | **0** |
| `DiskConnectionsCreated` | 45,214 | 46,957 |
| `DiskConnectionsReused` | 25,080 | 27,131 |
| summed merge progress | 0.019 | 0.101 |

Two things stand out. `DiskConnectionsStored` is **zero throughout** — a merge's connections are never
returned to the idle pool, they are held active for its whole duration. And the held count **grows
steadily while the merge runs**, about 13/s here, rather than settling at whatever the merge needs.

That is what makes it a function of merge *duration* rather than merge size, and why no concurrency
setting bounds it: a long enough merge will exhaust any limit on its own. It also explains the
progress figures — a merge that has consumed the group can no longer acquire a connection to read its
next range, so it stops advancing while still holding everything it has.

## Why this is a livelock and not simply a limit

A limit that is reached should fail the work that exceeds it and let everything else through. Here the
opposite happens:

- merges acquire connections incrementally and hold them while they run;
- when a merge cannot acquire the next connection it throws, and the merge is retried;
- the retry re-acquires connections, so the group stays saturated;
- no merge ever assembles enough connections at once to finish.

Raising `disk_connections_hard_limit` from 45,000 to 52,000 changed nothing except the number in the
error message. Lowering `background_pool_size` from 32 to 16 to 8 did not help either, because the
per-merge demand is thousands of connections and a *single* merge can reach the limit alone.

We could find no setting that bounds what one merge takes. `s3_max_connections` in the profile does not
apply to background merges, and `max_connections` in the disk's own configuration did not change the
observed counts.

## It is not specific to `plain_rewritable`

The connection group is chosen by whether the S3 client belongs to a disk at all, not by what metadata
the disk keeps — `PocoHTTPClient.cpp`:

```cpp
auto group = for_disk_s3 ? HTTPConnectionGroupType::DISK : HTTPConnectionGroupType::STORAGE;
```

and the data read path is the same whichever metadata type is configured. Measured directly, with two
disks on the same bucket differing only in `metadata_type`, the same table definition, the same 16
parts and the same 3.00 GiB:

| disk | `metadata_type` | peak `DiskConnectionsTotal` during `OPTIMIZE FINAL` |
|---|---|---|
| `conntest_local` | `local` | 160 |
| `conntest_plain` | `plain_rewritable` | 141 |

The same within noise. So this affects any S3-backed MergeTree, and `plain_rewritable` is not the
cause — it is simply what we happened to be running. Anything sharing the `Disk` connection group is
exposed, and they all share it: one table's merges can starve every other disk on the server.

## The magnitude is surprising

These are six-column parts. A wide part is a handful of objects per column, so a merge of 11 parts
reads on the order of a few hundred objects — yet it holds ~3,700 connections. The A/B above is a
useful contrast: 16 wide parts and 3 GiB peaked at ~150 connections, so a 6x larger merge is using 25x
the connections. So this is not one
connection per object; something in the read path is opening connections per outstanding range request
rather than per file, and nothing caps the number outstanding. We have not confirmed the mechanism in
the source, and the ratio is the part of this report we are least sure of.

## Suggested fixes

1. **Bound the connections a single merge may hold**, and make that bound a setting. A merge that
   cannot get its budget should wait for it rather than take what is available and stall.
2. **Admission control**: do not start a merge unless its budget can be reserved. Better to run fewer
   merges to completion than many to a standstill.
3. **Release connections on failure.** A merge that throws for want of a connection should drop what it
   holds before being retried, so retries cannot ratchet the group to saturation.
4. **Reserve headroom for foreground work.** Background merges filling a connection group so completely
   that `ALTER TABLE ... REPLACE PARTITION` and ordinary `SELECT`s cannot run is the most damaging part
   of this: a stalled merge is an annoyance, a writer that cannot answer anything is an outage.
5. Failing all of that, **surface it**: a merge at `progress = 0` holding thousands of connections for
   an hour should be visible as something other than a normal in-flight merge.

## Reproducing

Write continuously to a table on an `s3_plain_rewritable` disk until it has a backlog of large parts —
ours reached 101 parts and 84 GiB — then let the background pool pick up several merges of 10 GiB-scale
part sets at once. Watch `system.merges` for `progress` that does not advance and
`CurrentMetrics.DiskConnectionsTotal` climbing to `disk_connections_hard_limit`, then try any other
query against a table on the same disk group.

## Capping merge size helps, but does not fix it

Lowering `max_bytes_to_merge_at_max_space_in_pool` from 500 GB to 2 GiB got merges advancing again -
0.019 to 0.101 in under two minutes, against 0.0002 in 278 s for an 18 GiB merge. Smaller merges finish
sooner, so they accumulate fewer connections before they are done.

It is a mitigation, not a fix: the accumulation continues, just against a shorter deadline. At ~13
connections/s and ~40 minutes per merge, three concurrent merges still project past the limit.

## Workaround

`SYSTEM STOP MERGES <table>` on the offending table. The connections are released immediately and the
rest of the server recovers. The parts stay unmerged, which costs read performance but keeps the server
usable; merges can be restarted when the writer is otherwise idle.
