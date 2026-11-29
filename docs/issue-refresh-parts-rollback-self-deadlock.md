# `refreshDataPartsOnce` self-deadlocks on `data_parts_mutex` when a commit throws

## Summary

When the commit of a newly found part fails, the `refresh_parts_interval` task of a read-only
`MergeTree` table deadlocks on its own parts lock. The `Transaction` is declared **after**
the `DataPartsLock`, so it is destroyed first, while the lock is still held. Its destructor
calls `rollback()` with no lock passed in, and `rollback()` then calls `lockParts()` again.
`SharedMutex` is not recursive, so the background thread blocks forever.

From then on, every reader of that table's part set blocks behind it, including
`system.tables` (`total_rows`, `total_bytes`), `system.parts`, and the asynchronous metrics
thread. Any query touching `system.tables` without a filter that excludes the table hangs
indefinitely and cannot be cancelled. The server still answers `/ping` and `SELECT 1`, so
health checks stay green. The only recovery is a restart.

Seen on 26.11.1.2457 (official build). The code is unchanged on master as of
[`9606242`](https://github.com/ClickHouse/ClickHouse/tree/960624284f7595cacc346fee1d1294603becb145).

## The code

[`MergeTreeData.cpp:4330`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/MergeTree/MergeTreeData.cpp#L4330-L4335),
in `refreshDataPartsOnce`:

```cpp
{
    auto part_lock = lockParts();
    Transaction transaction(*this, nullptr);
    preparePartForCommit(res.part, transaction, part_lock, false, false);
    transaction.commit(part_lock);
}
```

[`MergeTreeData.cpp:13490`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/MergeTree/MergeTreeData.cpp#L13490)
and [`:13549`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/MergeTree/MergeTreeData.cpp#L13549):

```cpp
MergeTreeData::Transaction::~Transaction()
{
    try { rollback(); } catch (...) { ... }
}

void MergeTreeData::Transaction::rollback(DataPartsLock * acquired_lock)
{
    if (!isEmpty())
    {
        ...
        std::optional<DataPartsLock> own_lock;
        auto & lock = acquired_lock ? *acquired_lock : own_lock.emplace(data.lockParts());   // <- blocks
```

`preparePartForCommit` adds the part to the transaction, so if anything after that throws
before `commit` clears `precommitted_parts`, the transaction is non-empty when it is destroyed.
The destructor runs during unwinding, `part_lock` is still alive because it was constructed
first, and `rollback()` takes the lock a second time. The `try/catch` in the destructor does
not help, because nothing throws: the thread just waits.

`commit(part_lock)` has several ways to throw with the lock held and the part precommitted
([`:13603`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/MergeTree/MergeTreeData.cpp#L13603)
onwards):

- `getActivePartsToReplace` →
  [`Part {} intersects part {}. It is a bug.`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/MergeTree/MergeTreeData.cpp#L8367)
  (`LOGICAL_ERROR`), or
  [`Part {} already exists`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/MergeTree/MergeTreeData.cpp#L8402)
  (`DUPLICATE_DATA_PART`);
- `MergeTreeTransaction::addNewPartAndRemoveCovered`;
- `removal_locks.store()`;
- `commitTransaction()` on the part storage.

On a refreshing reader, the first two are reachable without any bug of their own.
`refreshDataPartsOnce` adds parts but never retires parts that vanished from disk (see
[`issue-refresh-parts-does-not-retire-vanished-parts.md`](issue-refresh-parts-does-not-retire-vanished-parts.md)),
so the reader can keep a stale active part that the writer has since merged into a different
range. A new writer part can then intersect it.

The other call sites we checked get this right. The transaction is declared before the lock in
[`StorageMergeTree.cpp:4252`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/StorageMergeTree.cpp#L4252-L4257)
and [`:4889`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/StorageMergeTree.cpp#L4889-L4894).
[`MergeTreeData.cpp:8910`](https://github.com/ClickHouse/ClickHouse/blob/960624284f7595cacc346fee1d1294603becb145/src/Storages/MergeTree/MergeTreeData.cpp#L8910-L8911)
keeps the lock-first order, but installs the guard that makes it safe:

```cpp
MergeTreeData::Transaction transaction(*this, NO_TRANSACTION_RAW);
scope_guard rollback_tx_guard = [&]() { transaction.rollback(&lock); };
```

## How we hit it

We publish ~240 public datasets (~1200 tables) as `MergeTree` tables on a Cloudflare R2
`plain_rewritable` disk. A second ClickHouse server attaches them read-only and anonymously,
and serves a website from them. Every table sets `refresh_parts_interval` (300 s for
`cve_kev`) so that the public copy follows the writer without a restart. The website's index
page sums `total_rows` from `system.tables` over the whole database.

On 2026-11-28 the index page stopped loading. Requests hung without error; the oldest had been
running for 1785 s. `/ping` and `SELECT 1` answered normally.

The refresh task of `datasets.cve_kev` was hitting parts the writer had already merged away:

```
22:34:49 <Error> datasets.cve_kev (...): Part data/cve/store/5f1/.../all_541_542_2/ is broken and needs manual correction.
         Reason: Code: 499. DB::Exception: The specified key does not exist. ...
22:34:49 <Error> datasets.cve_kev (...): The new data part all_541_542_2 appears broken - skip loading
22:39:50 <Error> ... (the same, one refresh_parts_interval later)
```

and the same for `all_381_382_2`, `all_515_516_2` and `all_527_528_2`. Some time after that,
one refresh reached the commit block above and threw. The log level was `warning`, and the
destructor would have logged only after `rollback()` returned, which it never did, so the
exception itself is not in the log.

`system.stack_trace` (with `allow_introspection_functions = 1`) showed the stuck refresh:

```
DB::DataPartsLock::DataPartsLock(DB::SharedMutex&, DB::MergeTreeData const*)
DB::MergeTreeData::Transaction::rollback(DB::DataPartsLock*)
DB::MergeTreeData::Transaction::~Transaction()
DB::MergeTreeData::refreshDataPartsOnce(unsigned long)
<lambda in MergeTreeData::loadDataParts>          -- the refresh_parts_task
DB::BackgroundSchedulePool::...
```

`~Transaction` is called directly from `refreshDataPartsOnce`, not from anything it calls, so
this is the scope above. Behind it were four website queries and the asynchronous metrics
thread:

```
DB::DataPartsSharedLock::DataPartsSharedLock(DB::SharedMutex&)
DB::StorageMergeTree::totalRows(std::shared_ptr<DB::Context const>) const
DB::TablesBlockSource::generate()
...
DB::DataPartsSharedLock::DataPartsSharedLock(DB::SharedMutex&)
DB::MergeTreeData::getMaxPartsCountAndSizeForPartitionWithState(DB::MergeTreeDataPartState) const
DB::ServerAsynchronousMetrics::updateImpl(...)
```

We did not try `KILL QUERY`. The queries wait on a futex rather than at a cancellation point,
so it is unlikely to help. A server restart cleared it. After the restart, the new refresh of `cve_kev` loaded cleanly, and a check
about two hours later found no thread in `Transaction::rollback`.

A second refresh thread on the same server was meanwhile sitting in
`MetadataStorageFromPlainRewritableObjectStorage::load → S3ObjectStorage::tryGetObjectMetadata`
(a `HeadObject` read). It was not part of the deadlock; it is noted only so that nobody mistakes it
for the cause.

## Suggested fix

Destroy the transaction before the lock, or roll back under the lock already held:

```cpp
{
    Transaction transaction(*this, nullptr);
    auto part_lock = lockParts();
    preparePartForCommit(res.part, transaction, part_lock, false, false);
    transaction.commit(part_lock);
}
```

Declared in this order, the lock is released first during unwinding, and `~Transaction` then
takes it itself, as at the other call sites. Alternatively, keep the order and add the
`scope_guard ... transaction.rollback(&part_lock)` used at `MergeTreeData.cpp:8911`.

A failed commit of a part that a refresh found should probably not be fatal for the refresh
either. Catching it, logging it, and moving on to the next part would match how the
`ensureValidDenseIndex` failure just above is handled. Otherwise every later refresh throws
on the same part and skips everything after it. `refreshDataParts` already reschedules after an
exception, so with the ordering fixed the table would at least stay readable.

### A test

A failpoint that throws inside `Transaction::commit(DataPartsLock &)` after
`precommitted_parts` has been filled is enough to reproduce it. Take a table on a read-only
disk with `refresh_parts_interval = 1`, add a part directory behind it, enable the failpoint,
and wait for one refresh. Then `SELECT total_rows FROM system.tables WHERE name = '<t>'`
never returns. Without a failpoint, the natural trigger is an active part on the reader that
intersects a newer part from the writer, which is the situation described in
`issue-refresh-parts-does-not-retire-vanished-parts.md`.

## Workaround

Restart the server. To detect it, run a query against `system.stack_trace` for a thread in
`MergeTreeData::Transaction::rollback` under `refreshDataPartsOnce`, or alert on any query
reading `system.tables` that runs longer than a minute.
