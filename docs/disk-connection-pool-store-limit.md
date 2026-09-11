# The disk connection pool stops caching under load, and exhausts the ephemeral port range

> **Fixed upstream** by [ClickHouse#119078](https://github.com/ClickHouse/ClickHouse/pull/119078),
> merged 2026-09-10, which compares the store limit against the stored count. Verified on
> 26.9.1.1209 against this workload — the numbers are in "After the fix" at the end. The rest of this
> document is the original report, kept because the reasoning is what the fix was built from.

`disk_connections_store_limit` is compared against the *total* number of connections in the group —
active plus stored — rather than against the number of connections actually stored. A server that keeps
more concurrent connections open than the limit therefore never caches a single one: every HTTP request
to object storage opens a new TCP connection and closes it again. On a busy writer this exhausts the
host's ephemeral ports, and the failure surfaces as an unattributable network error rather than as a
ClickHouse limit.

Observed on 26.8.2, writing to Cloudflare R2 over `plain_rewritable` disks.

## What we see

A load that had been running for two days died with:

```
Code: 499. DB::Exception: Failed to get object info: Poco::Exception. Code: 1000, e.code() = 99,
Net Exception: Cannot assign requested address: 172.64.66.1:443
(while executing INSERT INTO ... FORMAT JSONEachRow)
```

At that moment the server held **56,460 sockets in `CLOSE-WAIT`** against two R2 addresses — 28,232 to
one and 28,228 to the other, which is the host's entire ephemeral port range (`32768–60999`, 28,231
ports) consumed twice over, once per destination address. It reached 66,657 while the server was
shutting down, because shutdown needs connections of its own to delete objects.

The pool's own counters say plainly what is happening:

| | |
|---|---|
| `DiskConnectionsCreated` | 1,935,132 |
| `DiskConnectionsReset` | 1,919,921 |
| `DiskConnectionsPreserved` | 32,551 |
| `DiskConnectionsReused` | 29,278 |
| `CurrentMetrics.DiskConnectionsStored` | **0** |
| `CurrentMetrics.DiskConnectionsTotal` | **11,987** |

**99.2% of connections are reset after a single request, and the pool holds nothing at all.**

## Where it comes from

`src/Common/HTTPConnectionPool.cpp`:

```cpp
bool isStoreLimitReached() const
{
    std::lock_guard lock(mutex);
    return total_connections_in_group >= limits.store_limit;
}
```

`total_connections_in_group` is incremented in `atConnectionCreate` for every connection, and counts
active connections as well as stored ones. `atConnectionDestroy` consults it before caching:

```cpp
if (!connection.connected() || connection.mustReconnect() || !connection.isCompleted()
    || connection.buffered() || group->isStoreLimitReached())
{
    ProfileEvents::increment(getMetrics().reset, 1);
    return;
}
```

So the condition being tested is not "is the cache full" but "is the server busy". Once concurrency
exceeds `store_limit`, caching switches off entirely and stays off — and the busier the server, the
more certainly it is off, which is exactly backwards. This writer runs about 12,000 concurrent
connections across 74 disks, well above the 10,000 default, so it never cached anything.

The effect is self-reinforcing: with no reuse, every request needs a fresh connection, so concurrency
and connection churn both rise, keeping the total further above the limit.

The sharpest way to put it is that **there is no setting that means "cache up to N idle connections"**.
Because `store_limit` bounds active plus stored, an operator whose concurrency approaches the port
range must choose between two ways of exhausting it:

- set it low, and caching switches off — every request opens and closes a TCP connection, and the
  churn fills the port range with `CLOSE-WAIT` and `TIME_WAIT`;
- set it high, and the cache itself holds that many sockets open.

We hit both within an hour of each other: 56,460 sockets in `CLOSE-WAIT` with `store_limit = 2000`,
then 38,871 live connections with `store_limit = 30000`, out of 55,295 available ports. A limit on the
*stored* count would express the intent — bound the idle cache — without bounding useful concurrency.

## Why the defaults cannot save you

`disk_connections_hard_limit` defaults to **200,000**. A Linux host has ~28,000 ephemeral ports by
default and 55,295 with a widened range. The hard limit is therefore between four and seven times
what the operating system can supply, so the port range is always exhausted first and the user sees
`Cannot assign requested address` from Poco instead of ClickHouse's own
`HTTP_CONNECTION_LIMIT_REACHED`, which names the limit and the group.

Note also that lowering `store_limit` — the intuitive response to "too many connections" — makes this
strictly worse, by guaranteeing the store limit is always reached. We did this and cut caching from
"almost none" to "none".

## A wrong turn worth recording: "merges hold 5,000 connections each"

While the caching was broken we measured ~5,000 established connections per merge, unchanged by
`s3_max_connections` (4096 -> 256 -> 64), by `max_connections` in each disk's configuration, or by
halving `background_pool_size`, and concluded that merge concurrency could not be bounded from
configuration.

**That was a misdiagnosis of the same root cause.** Merges were not holding thousands of connections;
with caching disabled they were creating and discarding them faster than the kernel could reclaim the
ports, and the group counter reflected the churn. None of those settings helped because none of them
addressed the churn. After the fix, nine concurrent merges need 5,682 connections in total — fewer
than one merge was supposedly holding before.

(Note also that lowering `background_pool_size` below 20 makes the server refuse to start:
`number_of_free_entries_in_pool_to_execute_mutation` defaults to 20 and must be smaller than the pool,
so it has to be lowered in the same change.)

## Suggested fixes

1. **Compare `store_limit` against the number of stored connections**, not the group total. That is
   what the setting's description says it does: "Connections above this limit reset after use." A
   separate counter for stored connections already exists as the `DiskConnectionsStored` metric.
2. **Default `hard_limit` below the ephemeral port range**, or clamp it at startup to something derived
   from `net.ipv4.ip_local_port_range`, so that exhaustion is reported by ClickHouse rather than by the
   kernel. A warning at startup when `hard_limit` exceeds the available port range would also do.
3. **Reap stale connections that are not the oldest.** `wipeExpiredImpl` walks a min-heap ordered by
   last-request time and returns at the first connection that is neither expired nor stale:

   ```cpp
   while (!stored_connections.empty())
   {
       auto connection = stored_connections.top();
       if (!isExpired(connection, is_soft_limit_reached) && !isStale(*connection))
           return stored_connections.size();
       ...
   }
   ```

   The early return is correct for expiry, which is ordered by age, but staleness is not: a peer can
   close a newer connection while an older one stays healthy, and such a connection is never examined.
   This is minor next to (1) but it is the same class of problem.

## Reproducing

Any workload that holds more concurrent object-storage connections than `disk_connections_store_limit`
will show `DiskConnectionsStored = 0` alongside a `DiskConnectionsReset` count that tracks
`DiskConnectionsCreated`. Concurrent inserts and merges across a few dozen `s3_plain_rewritable` disks
reach it easily. Watch `ss -tan state close-wait | wc -l` climb toward the ephemeral port count.

## What we did meanwhile

Set `disk_connections_store_limit` to 30,000 — above this writer's concurrency, so caching happens at
all — and `disk_connections_hard_limit` to 40,000, below the widened port range so that hitting it is
reported as a ClickHouse error. Widened `net.ipv4.ip_local_port_range` to `10240 65535`. These are
workarounds for a limit whose comparison is against the wrong quantity.


## After the fix

Same workload, same host, 26.9.1.805 against 26.9.1.1209 with `disk_connections_store_limit` at 2,000 —
a value that under the old code disabled caching outright:

| | before | after |
|---|---|---|
| `DiskConnectionsTotal` | 40,187 | **5,682** |
| Established sockets | 21,641 | **5,692** |
| All sockets (of 55,295 ports) | 43,506 | **6,878** |
| Concurrent merges | 7 | 9 |
| `DiskConnectionsReset` | 20,545,836 | 1,670 |
| `DiskConnectionsReused` | 49,216 | 18,166 |
| Reuse rate | 0.24% | **92%** |

Seven times fewer connections while running *more* merges, and port usage down from saturated to 12%.
The workarounds this collection carried - `s3_max_connections` cut to 64, `background_pool_size` halved
to 16 - have been reverted; only the modest `store_limit` and the hard limit below the port range
remain, and those are now doing what their names suggest.
