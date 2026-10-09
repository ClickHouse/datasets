# `plain_rewritable`: the metadata lock is held across object-storage I/O

> **Fixed upstream.** [ClickHouse#118490](https://github.com/ClickHouse/ClickHouse/pull/118490),
> merged 2026-10-07, replaces the disk-wide `metadata_mutex` with `PathLocks`: hierarchical locks
> over normalized paths, where two paths conflict only when one is an ancestor of the other, taken
> FIFO so there is no lock ordering, no deadlock, and a root-level request cannot be starved.
> Transactions on unrelated paths now run their object-storage requests concurrently. The same change
> fixes a permanent object leak when the server was killed mid-removal.
>
> Re-measured here on 26.10.1.1869, with census2012 writing to the same disk throughout - every
> symptom below, in the order this document reports them:
>
> | | measured here, before | after |
> |---|---|---|
> | merges of unrelated tables parked at `progress = 1` | 12+ minutes | **0 parked**, oldest 2 s |
> | `CREATE TABLE` on the busy disk | 19 minutes | **0.63 s** |
> | `SELECT count()` on an unrelated table | 5-12 minutes | **0.057 s** |
> | `SELECT FROM system.parts` while writing | blocked, delayed later queries | **0.127 s** |
> | `DROP TABLE` | hours | **2.1 s** |
> | threads parked on the metadata lock | 137 | **3** |
>
> The PR's own problem statement cites the three headline measurements from this document. It is kept
> as written below, as the record of what the problem was.

A handover note. The problem is one `std::unique_lock` whose scope includes every S3 request a metadata
transaction makes, which serialises all writes to a `plain_rewritable` disk across the whole server.
Everything below was measured on ClickHouse 26.8.2.7 against Cloudflare R2; the code references are to
`master` as of 2026-09-06.

## What we see

A collection of public datasets is stored on one `plain_rewritable` disk on R2 (~350 M rows, 39 k
objects). Under load, the writer behaves as if it were single-threaded:

- Merges of unrelated tables sit at `progress = 1` in `system.merges` for **twelve minutes and more**,
  all of them parked in `MetadataStorageFromPlainRewritableObjectStorageTransaction::commit` →
  `pthread_mutex_lock` (from `system.stack_trace`, with `allow_introspection_functions = 1`).
- A `CREATE TABLE` took **19 minutes** and did not respond to `KILL QUERY`; `SELECT ... FROM
  system.tables` blocked behind it.
- Object deletion after a large load proceeds at **five to ten objects per second** and keeps that up
  for the best part of an hour, during which everything else on the server is slow. The same bucket
  deletes 100 objects in 1.3 s through one `DeleteObjects` call, and takes 300 MB in under two seconds,
  so neither the network nor R2 is the limit.
- `ALTER TABLE ... MOVE PARTITION TO TABLE` between two tables **on the same disk** copies every object
  and then deletes the source: 22 M rows in 21 parts took 11 minutes, and a single 77 GiB part took over
  an hour. Wall-clock cost tracks (number of parts x files per part), not bytes.
- Plain `SELECT count()` against a table with an `INSERT` in flight waits **five to twelve minutes**
  and reads zero rows in the meantime, while the insert itself keeps making progress. So does
  `SELECT ... FROM system.parts`, which then delays every query issued after it. Splitting the
  collection into one disk per dataset scoped this to the dataset being written, but did not remove it:
  with four datasets loading at once, reading any one of the four is impractical.

## Where it comes from

`src/Disks/DiskObjectStorage/MetadataStorages/PlainRewritable/MetadataStorageFromPlainRewritableObjectStorage.cpp`,
`MetadataStorageFromPlainRewritableObjectStorageTransaction::commit`:

```cpp
{
    std::unique_lock lock(metadata_storage.metadata_mutex);

    /// 1. Setup up-to-date fs into snapshot being used during commit.
    commit_snapshot->setRoot(metadata_storage.fs.takeReadWriteSnapshot()->getRoot());

    /// 2. Execute all operations on top of write set.
    operations.commit();

    /// 3. Exchange metadata with updated fs.
    metadata_storage.fs.applySnapshot(commit_snapshot);
}
```

Step 2 is where the I/O happens. `MetadataOperationsHolder::commit` runs each operation's `execute()`,
and in
`MetadataStorages/PlainRewritable/MetadataStorageFromPlainRewritableObjectStorageOperations.cpp`
every one of them talks to object storage inside `execute()`:

| operation | what `execute()` does remotely |
|---|---|
| `CreateDirectoryOperation` | `writeObject` of `prefix.path` |
| `MoveDirectoryOperation` | `readObject` + `writeObject` of `prefix.path` |
| `RemoveDirectoryOperation` | `removeObjectIfExists` |
| `WriteFileOperation`, `UnlinkMetadataFileOperation` | `copyObject` + `removeObjectIfExists` |
| `CopyFileOperation`, `MoveFileOperation` | `copyObject` (x2 in the swap case) + `removeObjectIfExists` |
| `RemoveRecursiveOperation` | `removeObjectsIfExist` over the whole subtree |

So one lock, per disk, is held for the duration of an arbitrarily long sequence of round trips to S3.
`MOVE PARTITION` of a large part is thousands of `copyObject` calls under that lock; a `DROP TABLE` is
tens of thousands of deletes.

## Why narrowing it looks feasible

`metadata_mutex` is taken in exactly three places (`dropCache`, `refresh`, and the `commit` above). In
particular **reads never take it**: `existsFile`, `existsDirectory` and friends go through
`fs.takeReadOnlySnapshot()`, and `FsMetadata` guards only the `shared_ptr` swap with its own small
mutex. `FsSnapshot` is copy-on-write — `updateInfo` clones the nodes along the modified path
(`Metadata/FsSnapshot.cpp`), so a writer never mutates a tree a reader is holding.

The transaction machinery is already shaped for optimistic concurrency and simply is not used that way:

- `UncommittedState` records, in `Preconditions`, exactly which directories the transaction depends on
  (`expected_directory_remote_paths`, `expected_missing_directories`).
- `MetadataStorageFromPlainObjectStorageValidatePreconditionsOperation` is prepended to the operation
  list so those facts are re-checked against the state at commit time.
- `MetadataOperationsHolder::rollback` already undoes executed operations in reverse via `undo()`.

In other words, the conflict domain of a transaction is known before it commits, the in-memory
structure supports concurrent versions, and there is a validation step and a rollback path. What is
missing is that the critical section was drawn around the whole commit instead of around the parts that
actually need mutual exclusion.

## The obstacle to be solved

It is not enough to move `operations.commit()` out of the lock. The apply step is a read-modify-write of
the **entire tree**:

```cpp
commit_snapshot->setRoot(fs.takeReadWriteSnapshot()->getRoot());   // read
...                                                                // modify
fs.applySnapshot(commit_snapshot);                                 // write back the whole root
```

If two commits overlap, the second `applySnapshot` discards whatever the first one published. Any change
here has to make the apply step either

- **replay-based**: record the tree edits an operation makes (`recordDirectoryPath`, `moveDirectory`,
  `removeDirectory`, the file-level equivalents) and, under a short lock, apply just those edits to the
  current latest snapshot; or
- **compare-and-swap**: keep `setRoot`/`applySnapshot` but make the apply conditional on the root not
  having changed since it was read, retrying (or failing the transaction) otherwise. Cheap to implement,
  but retrying means re-doing the I/O, so it only pays off when conflicts are rare.

The second obstacle is that object-storage side effects are not transactional. Two commits touching the
same directory can interleave destructively no matter what the in-memory structure does, so the I/O of
conflicting transactions must still be serialised.

## Suggested shape

1. **Keep a global lock only for snapshot read and apply.** Reduce `metadata_mutex` to guarding
   `takeReadWriteSnapshot()` / `applySnapshot()` plus the precondition check, using the replay-based
   apply above. This is the part that must be atomic; it is microseconds of work.

2. **Serialise the I/O per path, not per disk.** The set of directories a transaction reads and writes
   is already known (`Preconditions` plus the operations' target paths). Take keyed locks over that set,
   in a deterministic order (sorted normalized path) to avoid deadlock, for the duration of
   `operations.commit()`. Transactions on different tables — the overwhelmingly common case — then run
   their S3 requests concurrently.

3. **Then reconsider what the operations do.** Once commits are concurrent, two further things become
   worth fixing, and they are the ones that dominate our wall-clock:
   - `MoveFileOperation` / `CopyFileOperation` copy object data when a *directory rename* would do. On
     `plain_rewritable` the object keys under `db/<prefix>/` never change; a directory's logical name is
     the body of one `prefix.path` object. `MOVE PARTITION` between tables on the same disk should
     therefore be a handful of `prefix.path` rewrites, not a copy of every column file. Today it is a
     full physical copy, which is why swapping a 77 GiB part takes an hour.
   - The path map is loaded with **two requests per directory**: a `ListObjects` of each
     `db/__meta/<hash>/` prefix followed by a `GetObject` of the single `prefix.path` inside it (measured:
     765 directories → 761 `ListObjects` + 753 `GetObject`, 2.3 s, versus 2 requests and 0.18 s for an
     empty prefix). A single recursive `ListObjectsV2` of `db/__meta/` returns all of those keys in one
     request; the per-prefix listings discover nothing extra. The `GetObject`s cannot be avoided — the
     logical path is in the body, deliberately, so that a rename is one atomic `PutObject` — but halving
     the request count and raising the concurrency of the remaining reads would make attaching a large
     collection noticeably cheaper.

## How to verify a change

- **Concurrency**: run `OPTIMIZE TABLE ... FINAL` on several unrelated tables of one disk at once and
  watch `system.merges`; today all but one sit at `progress = 1`. They should proceed together.
- **Contention under a long operation**: start `ALTER TABLE big MOVE PARTITION ... TO TABLE other`, and
  concurrently `CREATE TABLE`/`INSERT` into an unrelated table on the same disk. Today the latter blocks
  for the whole duration.
- **Regression risk**: two transactions that genuinely conflict (same directory, e.g. a rename racing a
  removal) must still be serialised or must fail cleanly — `Preconditions::runChecks` should reject the
  loser rather than let both commit.
- **Numbers to compare**: wall-clock of a load that produces many parts (ours: 22 M rows into a
  22-column table, 21 parts, swapped through a staging table), and the object-operation rate during a
  large `DROP TABLE`.

## Context

The workload is https://github.com/ClickHouse/datasets — a collection of public datasets published on
one R2 bucket and attached read-only by third parties. We worked around the contention on our side by
splitting the collection into one `plain_rewritable` disk per dataset, which scopes the lock per dataset
and made loading several times faster (mgbench 70 min → 6, job 42 → 9, cell_towers 7 → 2). That is a
workaround for a shared bucket; it does not help a single large table, and it should not be necessary.

## Follow-up

[atomic-directory-removal.md](atomic-directory-removal.md) is the largest single source of work on
this lock: MergeTree removes a part file by file, and `plain_rewritable` implements a file unlink as
a full copy of the blob to a temporary key followed by two deletes - so a part is removed by first
copying its own data across object storage, all under the mutex described above. The recursive
removal path, which does none of this, already exists and is only taken when the part has no
checksums.
