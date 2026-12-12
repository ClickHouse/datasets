# A readonly table whose load lost a race with the owner stays broken until restart, and takes `system.tables` with it

Filed as [ClickHouse/ClickHouse#140671](https://github.com/ClickHouse/ClickHouse/issues/140671) on 2026-12-12.

## Summary

A readonly `MergeTree` table over the directory of a live table (a `s3_plain_rewritable` disk with
`readonly = true` on the same endpoint) can lose a race with the writer while loading: the writer
removes `mutation_N.txt` between the reader listing it and reading it. Since
[0e12a4d0f5](https://github.com/ClickHouse/ClickHouse/commit/0e12a4d0f5) ("Report a mutation entry
that the owner of a shared directory removed while a readonly table loaded") this is reported
clearly:

    Code: 107. DB::Exception: The mutation entry mutation_4539.txt of the readonly table
    datasets.clickpy_pypi_downloads_per_day_by_version_by_installer_by_type (3fd52299-...) was
    removed by the table that owns the directory while this table was loading it. Reload the
    metadata of the disk (SYSTEM DROP DISK METADATA CACHE __tmp_internal_2960...) and retry the
    attach. The read failed with: The specified key does not exist. (FILE_DOESNT_EXIST)

The code comment calls the error transient, and the message says what to do. Three problems remain:

1. **The server doesn't retry.** The fix is mechanical (refresh the disk's metadata, load
   again), and the server knows the disk is readonly and that the entry is gone; it has already
   checked both before throwing.
2. **The suggested retry is impossible.** The failed asynchronous load job is cached, and every
   later operation on the table waits on it and rethrows it:

       DETACH TABLE datasets.clickpy_...   -> Code: 722. Waited job failed: Code: 696. Load job
                                              'startup table datasets.clickpy_...' -> Code: 695. ...
                                              Code: 107 ... (ASYNC_LOAD_WAIT_FAILED)
       SYSTEM DROP DISK METADATA CACHE ... -> succeeds, changes nothing
       ATTACH TABLE datasets.clickpy_...   -> the same Code 722

   So "retry the attach" can't be done without first detaching, and the table can't be detached.
   The only way out is a server restart.
3. **One broken table breaks every `system.tables` query in its database.**
   `SELECT count() FROM system.tables WHERE database = 'datasets'` also throws the Code 722 above.
   A server that serves a catalogue of 3,000+ tables therefore fails every page that lists tables
   because one of them hit a race.

Seen on 26.12.1.1286 (official build). The code is unchanged on master as of
[`5de7614`](https://github.com/ClickHouse/ClickHouse/blob/5de76149c219c98ce0acf7fc5e799275ea6ce2f7/src/Storages/StorageMergeTree.cpp#L2029-L2070).

## What happened

- 2026-12-11 20:28: the reader server (readonly copy of a 3,400-table database, `lazy_load_tables`)
  restarts. The writer is running a long backfill into the clickpy tables, which creates and
  clears mutations continuously (the entry number was 4539).
- 20:36:11: the async load of one clickpy table fails with the Code 107 above.
- From then until a restart at 2026-12-12 01:38, every request to the website's index page
  (which reads `total_rows` from `system.tables`) returned HTTP 500. That was 5 hours.
- The DETACH / DROP DISK METADATA CACHE / ATTACH sequence the message suggests failed as shown
  above. `systemctl restart` fixed it.

## Why retrying is safe

The owner removes a mutation entry in only two ways, and in both a load from a fresh snapshot is
consistent:

- `clearOldMutations`: the mutation is done for every part, and more than
  `finished_mutations_to_keep` newer ones are done too. The fresh snapshot lists no active part
  below its version.
- `KILL MUTATION`: the owner no longer applies it, so the reader shouldn't either.

So the right reaction to "the entry was listed but its object is gone" on a readonly disk is to
refresh the disk's metadata and run `loadDataParts` + `loadMutations` again from the new snapshot.
Retrying only the mutation listing is not enough, because the parts were loaded from the old
snapshot (the constructor calls `loadDataParts` at
[L270](https://github.com/ClickHouse/ClickHouse/blob/5de76149c219c98ce0acf7fc5e799275ea6ce2f7/src/Storages/StorageMergeTree.cpp#L270)
before `loadMutations` at
[L286](https://github.com/ClickHouse/ClickHouse/blob/5de76149c219c98ce0acf7fc5e799275ea6ce2f7/src/Storages/StorageMergeTree.cpp#L286)).

## Suggested fixes

In order of how much each would have helped here:

1. **Retry the table load internally** on this specific error on a readonly disk: call
   `disk->refresh()` (or the equivalent of `SYSTEM DROP DISK METADATA CACHE`) and reconstruct,
   a few times with a short backoff. The test
   `05227_readonly_table_concurrently_removed_mutation_entry.sh` already reproduces the race with
   the `storage_merge_tree_load_mutations_pause_before_read` failpoint. It currently asserts that
   the first load fails and the next one succeeds; it would instead assert that the first one
   succeeds.
2. **Let a table whose load failed be detached** (and dropped), without waiting on and rethrowing
   the failed job. Then the advice in the message can actually be followed, and an operator can
   recover without restarting.
3. **Don't fail `system.tables` for a table that failed to load.** Return the row with NULL
   `total_rows`/`total_bytes` (and ideally the load error in a column), like a table that is not
   loaded yet. At minimum, apply this when the query doesn't select the columns that need the
   storage.

## Workaround in this repository

`infra/reader/watchdog.sh` runs from cron every five minutes. It runs the same `system.tables`
query the site runs, plus the index page itself. After two failures a minute apart it restarts
the reader. It waits 30 minutes after a start, skips while a publish runs, and restarts at most
once an hour. It also covers the hang described in
[issue-refresh-parts-rollback-self-deadlock.md](issue-refresh-parts-rollback-self-deadlock.md).
A restart takes about 2.5 minutes to listen and a few more minutes to finish loading tables, so
this caps an outage at roughly 10-15 minutes instead of "until someone notices".
