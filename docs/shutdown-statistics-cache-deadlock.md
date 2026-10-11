# Shutdown deadlocks in `MergeTreeData::stopStatisticsCache()`

**Version:** 26.10.1.1869 (revision 54515, git hash 4790728581), aarch64, self-built binary.
**Status:** observed 2026-10-11 on the writer for this collection; not yet filed upstream.

## Symptom

`systemctl restart clickhouse-server` never completes. The service sits in
`deactivating (stop-sigterm)` indefinitely — the unit has `TimeoutStopUSec=infinity`, so systemd
waits forever and the restart never happens. The process stays alive with its full thread count
(1,143 here) and burns about four cores doing nothing useful.

It is not slow, it is stopped. Over twelve minutes:

- thread count moved 1,151 → 1,143 and then held;
- every table logged `Start preparing for shutdown` (428 of them) and **not one** logged completion;
- network traffic to object storage fell to 34 KB/s on 3 connections, from 1,553 MB/s on 988;
- 393 of 400 sampled threads sat in `futex_do_wait`, the rest in timers and polls;
- the only log output was the system tables flushing themselves, plus an endless stream of
  `<Warning> MergeMutateSelectedEntry: MergeMutateSelectedEntry was not finalized, the finalization
  will be done ...` for `system.trace_log`, `system.part_log` and friends — the background scheduler
  still selecting merges and immediately cancelling them, which is where the four cores go.

## Where it is stuck

One thread, holding up all 428 tables:

```
Thread 993 (LWP 3515190) "ThreadPool":
#0  futex_wait (futex_word=0xf8bd24871f30, expected=2, private=0)
#1  __GI___lll_lock_wait (futex=0xf8bd24871f30)
#3  ___pthread_mutex_lock (mutex=0xf8bd24871f30)
#4  std::__1::mutex::lock()
#5  DB::BackgroundSchedulePoolTaskInfo::deactivate()
#6  DB::MergeTreeData::stopStatisticsCache()
```

`stopStatisticsCache()` calls `deactivate()` on the statistics-cache task, `deactivate()` takes the
task's mutex and waits for the task to stop, and the mutex is never released. Shutdown is
single-threaded through `prepareForShutdown`, so one table that cannot deactivate its task blocks
every table behind it — hence 428 starts and no finishes.

The matching `BackgroundSchedulePool` threads are all parked in `threadFunction()` waiting for work,
which is consistent with the task holding its own mutex across a re-schedule and `deactivate()`
waiting on a task that will never run again.

## How it was reached

A restart issued while 56 large merges were running — each one 19 input parts, around 1.4 GiB of
output, 104 columns, and all of them cancelled by the shutdown. The merges themselves exited: by
the time the stacks were taken there was not a single `MergeMutate` thread left, and object storage
had gone quiet. The deadlock is in what runs after them.

Not reproduced deliberately. The suspicion is the race between cancelling a lot of merge entries at
once and deactivating the per-table background tasks, since the `MergeMutateSelectedEntry was not
finalized` warnings keep arriving for the whole duration of the hang.

## Working around it

`kill -9` on the main PID. Everything recovers: committed parts on a `plain_rewritable` disk are
durable, partially written parts are dropped as temporary on the next start, and the loaders here
resume from their ledger tables. Stop the loaders first so no INSERT is in flight, then kill, then
let systemd bring it back.

## Why it matters here

Restarting this writer is routine — a binary upgrade, a config change, draining a bad merge
backlog — and it already costs about 25 minutes to reload 428 tables. An unbounded hang on top of
that, in a unit configured to wait forever, turns a planned restart into an outage that needs a
human with `kill -9`. A timeout on the deactivate, or finishing the merge-entry finalisation before
`prepareForShutdown` walks the tables, would make the restart bounded again.
