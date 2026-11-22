# The store/ garbage collector hides a live table when `async_load_databases` is on

## Summary

`DatabaseCatalogCleanupStoreDirectoryTask` walks `store/` once a day and, for every directory
whose UUID it cannot find in the catalog, revokes all permissions on it and later deletes it. Its
own code says it must only run once databases are loaded:

```cpp
void DatabaseCatalog::startupBackgroundTasks()
{
    /// And it has to be done after all databases are loaded, otherwise cleanup_task may remove
    /// something that should not be removed
```

With `async_load_databases = 1` that is not guaranteed. Databases finish attaching in the
background, the task can run while a table is still being attached, `hasUUIDMapping` returns false
for a directory that does have a table behind it, and the directory is hidden:

```cpp
if (!hasUUIDMapping(uuid))
    affected_dirs += maybeRemoveDirectory(disk_name, disk, jt->path());
...
disk->setLastModified(unused_dir, Poco::Timestamp::fromEpochTime(current_time));
disk->chmod(unused_dir, 0);
```

The table keeps working until something reads a part from disk, and then every query against it
fails with a permission error that points at the data directory rather than at the cause.

## What it looks like

A server serving a website from a local `site.assets` table started answering every request with:

```
Code: 76. DB::Exception: Cannot open file .../store/6bb/6bb6a6d1-.../all_1_17_4/data.bin:
, errno: 13, strerror: Permission denied ... in table site.assets (6bb6a6d1-...)
located on disk default of type local ... (CANNOT_OPEN_FILE)
```

On disk, exactly one directory out of the four under `store/` had lost its permissions, while the
parts inside it were untouched:

```
d--------- 6 ubuntu ubuntu  store/6bb/6bb6a6d1-c3ae-43e5-8dec-0bf75d37357e/   <- the table
drwxr-x--- 2 ubuntu ubuntu  store/6bb/6bb6a6d1-.../all_1_17_4/                <- its parts
```

The table was present in `system.tables` throughout, with `data_paths` pointing at that exact
directory, so the catalog did know about it by the time anyone looked.

## How to tell it is this and not something else

Three fingerprints, all of which follow from the code above:

1. **The mode is exactly `000`** on the directory and nothing inside it.
2. **`atime` and `mtime` are identical and whole-second** - `.000000000` - because
   `setLastModified` is called with `Poco::Timestamp::fromEpochTime(time(nullptr))`. A normal
   write leaves sub-second precision. `ctime` keeps its sub-second part, from the `chmod`.
3. **It recurs at the same second each day**, because the task reschedules itself with
   `database_catalog_unused_dir_cleanup_period_sec`, which defaults to 86400. Observed at
   23:24:39 on two consecutive days, 6 ms apart.

The message `Removing access rights for unused directory ... (will remove it when timeout exceed)`
is logged at `INFO`, so a server running at `warning` or above shows nothing at all.

## Why it matters more than a permission error

Hiding is the first half. `maybeRemoveDirectory` deletes the directory once
`database_catalog_unused_dir_rm_timeout_sec` has passed, which defaults to **30 days**. A table
hidden on 2026-11-20 would have had its data deleted on 2026-12-20. Restoring the mode by hand
resets that clock and the table is hidden again the next day, so the symptom looks like a daily
nuisance while the actual outcome is silent data loss a month later.

## Suggested fix

Either gate the task on databases having finished loading when `async_load_databases` is set - the
comment already says that is the requirement - or make `hasUUIDMapping` wait for the load to
settle before concluding a directory is unused. A directory that cannot be attributed while
loading is still in progress is not evidence of garbage.

A smaller improvement regardless: `LOG_INFO` is too quiet for an action whose next step is
deletion. Revoking access to a directory that turns out to belong to a live table should be at
least a warning.

## Workaround

On a server where the collector has nothing legitimate to do - a read-only replica whose data
lives on object storage, say - push all three timeouts out:

```yaml
database_catalog_unused_dir_cleanup_period_sec: 315360000
database_catalog_unused_dir_hide_timeout_sec: 315360000
database_catalog_unused_dir_rm_timeout_sec: 315360000
```

Not zero. Zero disables the task only at startup, where `createBackgroundTasks` checks the period
before creating it; on a running server the task re-arms itself with
`scheduleAfter(period * 1000)` at the end of every run, so zero means "immediately" and spins.

## Environment

- ClickHouse 26.11.1.2457, Linux aarch64
- `async_load_databases = 1`, one Atomic database attached with `lazy_load_tables = true` holding
  731 tables on object storage, plus a small local Atomic database with a single table
- Reproduced on two consecutive days without intervention
