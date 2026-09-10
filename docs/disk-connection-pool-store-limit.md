# The disk connection pool stops caching under load, and exhausts the ephemeral port range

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

## Merge connection use cannot be bounded from configuration

Separately from the caching problem, a merge over `plain_rewritable` parts holds roughly **5,000
established connections**, and we could not find a setting that bounds it. Measured with 8 concurrent
merges and no other load: 40,442 connections. Unchanged by any of

- `s3_max_connections` in the default profile (4096 -> 256 -> 64),
- `max_connections` in each disk's own configuration (64),
- `background_pool_size` (32 -> 16, halving concurrent merges).

Halving the merge slots did not halve the connections; the per-merge figure simply stayed at ~5,000.
Whatever governs how many objects a merge reads concurrently is not reachable through these settings,
and on a host with ~55,000 ephemeral ports that puts a ceiling of about ten concurrent merges on any
`plain_rewritable` deployment, whatever the pool limits say.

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
