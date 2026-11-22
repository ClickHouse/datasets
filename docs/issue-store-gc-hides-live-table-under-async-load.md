# `store/` cleanup chmod 0s the directory of a live, attached table when `async_load_databases` is on

Ready to file against ClickHouse/ClickHouse. Related: #111837 is the same code path reached by a
different route (a `.sql` lost to power loss, leaving recoverable data the task then destroys).
This one needs no crash and no unusual storage layout: the table is attached, healthy, and listed
in `system.tables` the whole time.

---

### Describe what's wrong

`DatabaseCatalogCleanupStoreDirectoryTask` removes every permission from the data directory of a
table that is attached and in use, and would delete it 30 days later. The trigger is
`async_load_databases`.

The task's own code says when it is safe to run:

```cpp
void DatabaseCatalog::startupBackgroundTasks()
{
    /// And it has to be done after all databases are loaded, otherwise cleanup_task may remove
    /// something that should not be removed
```
— `src/Interpreters/DatabaseCatalog.cpp:275-277` (master)

With `async_load_databases = 1` that precondition does not hold. Databases finish attaching in the
background, so the task can run while a table is still being attached, find no UUID mapping for a
directory that does have a table behind it, and treat it as garbage:

```cpp
/// Order is important
if (!hasUUIDMapping(uuid))
{
    /// We load uuids even for detached and permanently detached tables,
    /// so it looks safe enough to remove directory if we don't have uuid mapping for it.
    /// No table or database using this directory should concurrently appear,
    /// because creation of new table would fail with "directory already exists".
    checked_dirs += 1;
    affected_dirs += maybeRemoveDirectory(disk_name, disk, jt->path());
}
```
— `DatabaseCatalog.cpp:2348-2357`

The comment's safety argument is about *detached* tables. It does not cover "attached, but the
loader has not got to it yet", which is what asynchronous loading introduces.

The damage is done in two steps, both `LOG_INFO` only:

```cpp
LOG_INFO(log, "Removing access rights for unused directory {} from disk {} (will remove it when timeout exceed)", ...);
disk->setLastModified(unused_dir, Poco::Timestamp::fromEpochTime(current_time));   // :2398
disk->chmod(unused_dir, 0);                                                        // :2401
...
LOG_INFO(log, "Removing unused directory {} from disk {}", unused_dir, disk_name);
disk->chmod(unused_dir, S_IRWXU);
disk->removeRecursive(unused_dir);                                                 // :2419
```
— `maybeRemoveDirectory`, `DatabaseCatalog.cpp:2370-2420`

### Expected behaviour

A directory whose UUID cannot be resolved *while database loading is still in progress* is not
evidence of garbage. Either hold the task until loading has settled when `async_load_databases` is
set — which is what the existing comment already asks for — or have `hasUUIDMapping` distinguish
"no such table" from "not loaded yet".

### What actually happens

Every query against the table fails, and the error points at the filesystem rather than at the
cause:

```
Code: 76. DB::Exception: Cannot open file
/.../store/6bb/6bb6a6d1-c3ae-43e5-8dec-0bf75d37357e/all_1_17_4/data.bin: , errno: 13,
strerror: Permission denied: (while reading from part
/.../store/6bb/6bb6a6d1-c3ae-43e5-8dec-0bf75d37357e/all_1_17_4/ in table site.assets
(6bb6a6d1-c3ae-43e5-8dec-0bf75d37357e) located on disk default of type local, from mark 0
with max_rows_to_read = 17): While reading part all_1_17_4: While executing
MergeTreeSelect(pool: ReadPoolInOrder, algorithm: InOrder). (CANNOT_OPEN_FILE)
```

On disk, the table's directory has lost its permissions while the parts inside it are untouched:

```
d--------- 6 ubuntu ubuntu  store/6bb/6bb6a6d1-c3ae-43e5-8dec-0bf75d37357e/   <- the table
drwxr-x--- 2 ubuntu ubuntu  store/6bb/6bb6a6d1-.../all_1_17_4/                <- its parts
drwxr-x--- 2 ubuntu ubuntu  store/6bb/6bb6a6d1-.../all_18_24_2/
```

and `system.tables` lists the table, with `data_paths` naming that exact directory:

```
database:   site
name:       assets
uuid:       6bb6a6d1-c3ae-43e5-8dec-0bf75d37357e
data_paths: ['/.../store/6bb/6bb6a6d1-c3ae-43e5-8dec-0bf75d37357e/']
```

### Three fingerprints that identify this rather than an external `chmod`

1. **Mode is exactly `000`** on the directory, and only on the directory — `chmod(unused_dir, 0)`.
2. **`atime` and `mtime` are identical and whole-second** (`.000000000`), because
   `setLastModified` is called with `Poco::Timestamp::fromEpochTime(time(nullptr))`. Ordinary
   writes leave sub-second precision. `ctime` keeps its sub-second part, from the `chmod` itself.
3. **It recurs at the same second every day**, from
   `scheduleAfter(database_catalog_unused_dir_cleanup_period_sec * 1000)` with its 86400 default.

Observed here on two consecutive days, 6 ms apart:

```
Modify: 2026-11-20 23:24:39.000000000 +0000   Change: 2026-11-20 23:24:39.598403224 +0000
Modify: 2026-11-21 23:24:39.000000000 +0000   Change: 2026-11-21 23:24:39.604490911 +0000
```

### How to reproduce

1. `async_load_databases = 1`.
2. An Atomic database with enough tables that loading takes a while — here, one attached with
   `lazy_load_tables = true` holding 731 tables on object storage — plus a small local Atomic
   database with a table whose directory has not been written to for over
   `database_catalog_unused_dir_hide_timeout_sec` (default 3600).
3. Leave the server running. Within a day the small table's directory is `chmod 0`'d.

The window is a race, so it will not fire on every start; it reproduced on two consecutive days
without intervention here. Lowering `database_catalog_unused_dir_hide_timeout_sec` and
`..._cleanup_period_sec` widens it considerably.

### Why this is worse than an outage

Hiding is only the first step. `maybeRemoveDirectory` deletes the directory once
`database_catalog_unused_dir_rm_timeout_sec` has passed — default **2592000 s, 30 days**. A table
hidden on 2026-11-20 would have had its data removed on 2026-12-20.

Restoring the mode by hand is the obvious reaction, and it hides the severity: the directory is
eligible again the next night, is re-hidden with a fresh `mtime`, and the 30-day clock restarts.
So the operator sees a daily nuisance, fixes it daily, and never learns that the end of the
sequence is `removeRecursive`.

Both steps log at `Information`. A server running at `warning` or above — the norm — shows
nothing at all, in the log, the journal, or any system table.

### Suggested fixes, in order of how much they would have helped

1. Do not run the task while database loading is outstanding under `async_load_databases`.
2. Raise the log level. Revoking access to a directory whose next scheduled action is deletion
   deserves more than `LOG_INFO`, and it should be visible in a system table.
3. Consider making the hide step reversible on discovery: if a table is later attached with a UUID
   whose directory was hidden, restore the mode and cancel the pending removal rather than leaving
   a live table unreadable.

### Workaround

Where the collector has nothing legitimate to do — a read-only replica whose data lives on object
storage, for instance — push all three timeouts out:

```yaml
database_catalog_unused_dir_cleanup_period_sec: 315360000
database_catalog_unused_dir_hide_timeout_sec: 315360000
database_catalog_unused_dir_rm_timeout_sec: 315360000
```

**Not zero.** Zero disables the task only at startup, where `createBackgroundTasks`
(`DatabaseCatalog.cpp:258-266`) checks the period before creating it at all. On a running server
the task re-arms itself at the end of every run with `scheduleAfter(period * 1000)`, reading the
live value, so setting zero through `SYSTEM RELOAD CONFIG` means "run again immediately".

### Environment

- ClickHouse **26.11.1.2457** (official build), Linux aarch64
- `async_load_databases = 1` (default)
- `database_catalog_unused_dir_cleanup_period_sec = 86400`,
  `..._hide_timeout_sec = 3600`, `..._rm_timeout_sec = 2592000` (all defaults)
- Code references are to `master` as of 2026-11-22
