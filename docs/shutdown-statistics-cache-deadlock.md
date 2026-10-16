# Server shutdown blocks indefinitely in `~MergeTreeData()` waiting for `refreshStatistics()`

An issue description, ready to hand over. Source references are to `master` at `6d45d0d2b2c6`; the
observation is from ClickHouse 26.10.1.1869 (revision 54515, git hash 4790728581) on aarch64,
against Cloudflare R2, on a writer holding 428 tables across 85 `plain_rewritable` disks. Third in
the series after [plain-rewritable-commit-lock.md](plain-rewritable-commit-lock.md) and
[atomic-directory-removal.md](atomic-directory-removal.md).

## The finding

`MergeTreeData::refreshStatistics()` walks every data part of a table and calls `loadStatistics()`
on each one, with **no cancellation check anywhere in the loop**. `~MergeTreeData()` calls
`stopStatisticsCache()`, which calls `deactivate()`, which waits for that loop to finish while
holding the task's `exec_mutex`. Table destruction therefore takes as long as a full statistics
refresh, and on object storage with thousands of parts that is unbounded.

Shutdown is serial across tables, so one such table stops the whole server. The systemd unit ships
with `TimeoutStopUSec=infinity`, so nothing ever breaks the wait: `systemctl restart` hangs forever
and needs a human with `kill -9`.

## What was observed

A `systemctl restart` issued while 56 large merges were running never completed. Twelve minutes in:

- the service was still `deactivating (stop-sigterm)`, main PID alive with 1,143 threads;
- all 428 tables had logged `Start preparing for shutdown`, and **not one** had logged completion;
- traffic to object storage had fallen to 34 KB/s on 3 connections, from 1,553 MB/s on 988;
- 393 of 400 sampled threads were in `futex_do_wait`;
- the process was burning ~410% CPU in the scheduler, which kept selecting merges for the system
  tables and immediately cancelling them: an endless stream of `<Warning> MergeMutateSelectedEntry:
  MergeMutateSelectedEntry was not finalized, the finalization will be done ...`;
- the merges themselves were gone — not one `MergeMutate` thread remained.

The thread holding everything up:

```
Thread 993 (LWP 3515190) "ThreadPool":
#0  futex_wait (futex_word=0xf8bd24871f30, expected=2, private=0)
#1  __GI___lll_lock_wait (futex=0xf8bd24871f30)
#3  ___pthread_mutex_lock (mutex=0xf8bd24871f30)
#4  std::__1::mutex::lock()
#5  DB::BackgroundSchedulePoolTaskInfo::deactivate()
#6  DB::MergeTreeData::stopStatisticsCache()
```

## The mechanism

`stopStatisticsCache()` is called from the `MergeTreeData` destructor
(`src/Storages/MergeTree/MergeTreeData.cpp:3749`, in `~MergeTreeData()` at 3734):

```cpp
void MergeTreeData::stopStatisticsCache()
{
    /// The task itself does not take the mutex, so waiting for it in `deactivate` under the lock is safe.
    std::lock_guard lock(refresh_stats_task_mutex);
    refresh_stats_stopped = true;
    if (refresh_stats_task)
        refresh_stats_task->deactivate();
}
```

The comment addresses a different deadlock — the task taking `refresh_stats_task_mutex` — and that
one is indeed avoided. The wait itself is the problem. In
`src/Core/BackgroundSchedulePool.cpp`, `deactivate()` (line 96) and `execute()` (line 138) both
take `exec_mutex`, and `execute()` holds it across the whole user callback:

```cpp
bool BackgroundSchedulePoolTaskInfo::deactivate()
{
    std::lock_guard lock_exec(exec_mutex);        // waits for a running execute()
    std::lock_guard lock_schedule(schedule_mutex);
    ...
}

void BackgroundSchedulePoolTaskInfo::execute()
{
    std::lock_guard lock_exec(exec_mutex);
    ...
    function();                                   // the whole refresh runs here
}
```

So `deactivate()` means "wait for the current run to finish", and the current run is
`refreshStatistics()` (line 3691):

```cpp
DataPartsVector data_parts = getDataPartsVectorForInternalUsage();
...
for (const DataPartPtr & data_part : data_parts)
{
    ProfileEvents::increment(ProfileEvents::LoadedStatistics);
    auto stats = data_part->loadStatistics();     // reads from the disk, per part
    estimator_builder.markDataPart(data_part);
    for (const auto & [column_name, stat] : stats)
        estimator_builder.addStatistics(column_name, stat);
}
```

There is no `deactivated` check, no shutdown flag, and no cancellation token in that loop. It runs
to the last part no matter what is waiting for it.

## Why object storage makes this unbounded

`refresh_statistics_interval` defaults to **300** — every table refreshes every five minutes, so at
any instant a large fraction of tables are mid-refresh. The loop is serial and the per-part cost is
a network round trip rather than a page-cache hit. On the R2 bucket behind this writer, first-byte
latency measures 83 ms at the median, 170 ms at p90 and 345 ms at p99. The two tables being loaded
when this happened had 3,027 and 2,508 active parts. One pass is therefore minutes of serial reads,
and `~MergeTreeData()` waits out every one of them.

On a local disk with a few hundred parts the same loop finishes in milliseconds, which is presumably
why it has never needed a cancellation check.

## Suggested fix

Any one of these closes it; the first is the smallest:

1. Check for cancellation inside the loop in `refreshStatistics()` — the `deactivated` flag, or the
   `refresh_stats_stopped` member that `stopStatisticsCache()` already sets before calling
   `deactivate()`. Setting the flag first and then waiting only works if something reads it.
2. Have `~MergeTreeData()` and shutdown use a non-blocking deactivate, since the point there is to
   stop the task rather than to join it, and the destructor's own comment explains that the members
   the task touches outlive the deactivate call.
3. Bound the wait and log a warning when it expires, so a restart is slow rather than infinite.

A timeout on the systemd unit would make the failure survivable but not correct; the restart would
still take `TimeoutStopSec` and then `SIGKILL`.

## What is inferred rather than observed

The blocked thread, the lock discipline, the absent cancellation check and the default interval are
all direct. The identity of the thread *holding* `exec_mutex` is not: the binary is built with
pointer authentication and `gdb` could not unwind past `pthread_cond_wait` on 1,101 of the 1,143
threads, so the running `refreshStatistics()` was never seen in a stack. It is the only caller that
takes that task's `exec_mutex`, which is why the conclusion follows, but a reproducer would want to
confirm it.

## Reproducing

Not reproduced deliberately. The shape to aim for: a table with several thousand parts on an
object-storage disk with realistic latency, `refresh_statistics_interval` at its default, and a
shutdown issued while a refresh is in flight. Dropping such a table should show the same wait
without needing to stop the server, since the destructor is the caller.

## Working around it

`kill -9` the main PID. Nothing is lost: committed parts on a `plain_rewritable` disk are durable
and partially written parts are discarded as temporary on the next start. Stop any loaders first so
no INSERT is in flight. Here the server came back and accepted queries three minutes later, against
the twelve it had already spent refusing to stop.

## Seen again on 2026-10-16, in `clickhouse-local`

Not a server this time. `lib/publish.sh` runs a throwaway `clickhouse local` that executes 215
`ATTACH TABLE` statements against a `plain_rewritable` disk, writing the collection's reader-facing
metadata. All 215 objects were written and confirmed in the bucket; the process then sat at 19% CPU
with **no S3 activity at all for six minutes** and never exited. Killing it left the published
metadata complete and correct - an anonymous reader attached the database and counted all 215
tables, and queried one of them end to end - so the hang is purely in teardown, after the work is
done.

That makes the failure worse than it looks from the server side: a batch tool that has finished its
job and cannot exit is indistinguishable, to anything waiting on it, from one that is still working.
`publish.sh` waits on that process before it will verify and before the caller can proceed.

Shape of this instance: 104 object-storage disks declared in the configuration, 215 tables attached
across them, nothing merging, nothing inserting. Elapsed before the kill: 35 minutes, of which the
last six were idle.
