# Proposal: an optional atomic directory removal in the disk interface

An issue description, ready to hand over. Measured on ClickHouse 26.10.1.1101 against Cloudflare R2,
on a writer holding 140 tables across 85 `plain_rewritable` disks. This is a sequel to
[plain-rewritable-commit-lock.md](plain-rewritable-commit-lock.md): the lock is the wound, and part
removal is the thing that keeps reopening it.

## The problem

Removing one MergeTree part from a `plain_rewritable` disk costs object-storage round trips
proportional to the number of files in the part, **including at least one `CopyObject`**, and all of
it happens while holding the one mutex that serialises every metadata write to that disk.

The path, from `system.stack_trace` on a live server:

```
IMergeTreeDataPart::remove
  DataPartStorageOnDiskBase::remove
    DiskObjectStorage::moveDirectory                       <- rename to delete_tmp_<name>
      DiskObjectStorageTransaction::commit
        MetadataStorageFromPlainRewritableObjectStorageTransaction::commit   <- takes the mutex
          MetadataStorageFromPlainObjectStorageUnlinkMetadataFileOperation::execute
            S3ObjectStorage::copyObject                    <- CopyObject
  DataPartStorageOnDiskBase::clearDirectory
    DiskObjectStorage::removeSharedFiles
      ... commit (the same mutex) ... one Delete per object
```

The `CopyObject` is there because a `plain_rewritable` disk stores the mapping from local path to
remote prefix as objects, and S3 has no rename: moving a directory means rewriting that mapping,
which is a copy plus a delete. The rename itself is inherited from filesystems, where it is the
standard way to make a removal look atomic - put the directory somewhere else under a name nobody
will read, then delete its contents at leisure. On object storage that safety device is the single
most expensive step in the operation.

## What it costs in practice

A backlog built up on one disk while 10 loader processes wrote to it:

| | |
|---|---|
| outdated parts awaiting removal | **41,261** (26,662 on one table, 12,774 on another) |
| `S3CopyObject` | 3.2/s |
| `Delete` on the busiest disk | 4.7/s |
| oldest `INSERT` queued behind the cleanup | **1 h 38 min** |
| threads parked in `MetadataStorageFromPlainRewritableObjectStorageTransaction::commit` | 137 |

Nothing was stuck - the deletions were progressing the whole time, at exactly the three to ten
object operations a second this storage sustains. That is the point. The same bucket accepts 1,000
keys in a single `DeleteObjects` call and takes 300 MB in under two seconds, so the limit is neither
the network nor R2; it is that removal is a per-file operation under a global per-disk lock.

## The proposal

Add an optional capability to the disk interface:

```cpp
class IDisk
{
    /// Whether removeDirectoryAtomic is implemented. Most disks cannot: POSIX has no atomic
    /// recursive directory removal, so DiskLocal and any object-storage disk whose metadata lives
    /// on the local filesystem must answer false.
    virtual bool supportsAtomicDirectoryRemoval() const { return false; }

    /// Makes the directory and everything beneath it invisible in one operation. The underlying
    /// objects may be reclaimed afterwards, asynchronously, outside any lock this call takes.
    virtual void removeDirectoryAtomic(const std::string & path);
};
```

**`MetadataStorageFromPlainRewritable` can implement it in O(1).** A directory there *is* a single
entry in the path-to-prefix mapping. Removing that entry makes every object beneath the prefix
unreachable, atomically, in one object operation. The data objects are then unreferenced and can be
deleted in bulk, 1,000 keys per `DeleteObjects` request, with the mutex released.

**MergeTree uses it where available.** `DataPartStorageOnDiskBase::remove()` checks the capability
and, when it is there, skips the rename to `delete_tmp_<name>` entirely and calls
`removeDirectoryAtomic`. The rename exists only to manufacture the atomicity that this call provides
directly.

Expected effect on `plain_rewritable`: the mutex is held for O(1) rather than O(files in part),
`CopyObject` disappears from the delete path, and object deletion becomes batchable outside the lock.
On every other disk, nothing changes.

## What has to be decided

**Orphan reclamation is the real design work.** Once the mapping entry is gone the objects beneath
the prefix are unreferenced; a crash between removing the entry and deleting them leaks them
silently and forever. Two options:

1. *Intent record.* Write a "prefix X is pending deletion" object, then remove the mapping entry,
   then delete the objects, then remove the intent. A background task drains intents left by a
   crash. Costs one extra object write per removal but needs no listing.
2. *Periodic sweep.* Compare prefixes present in the bucket against the mapping and delete what is
   unreferenced. Simpler, but a full listing of a large disk is expensive and the sweep must not
   race a concurrent create.

Option 1 is probably right; it keeps the cost proportional to the work rather than to the size of
the disk. Either way the leak is a new failure mode that does not exist today, and the issue should
not be closed without one of them.

**Other questions:**

- `clearDirectory` currently deletes the files it expects from the part's checksums and logs anything
  unexpected. Atomic removal drops that check. Is it worth keeping as a verification mode?
- Projections are subdirectories of the part. Removing the parent prefix must cover them - it does
  naturally if the mapping is prefix-based, but it should be tested rather than assumed.
- Detached parts, `MOVE PARTITION` and `RENAME TABLE` have the same `CopyObject` problem and would
  want an analogous `renameDirectoryAtomic`. Worth noting, probably not worth doing in the same
  change.
- Read-only servers attaching the same bucket (the published-dataset pattern) can be mid-query when
  a prefix vanishes. That is already true today, so this is not a regression, but it is worth
  stating in whatever documents the capability.

## Acceptance

A benchmark that removes N parts from a `plain_rewritable` table and reports wall clock, S3 request
counts by type, and the time the metadata mutex is held - before and after. The current numbers above
are the baseline to beat.

## Aside: `CopyObject` is invisible in `system.blob_storage_log`

While measuring this: `blob_storage_log` records only `Upload`, `Delete`, `MultiPartUploadCreate`,
`MultiPartUploadWrite` and `MultiPartUploadComplete`. There is no event type for a copy, so a disk
doing 3.2 `CopyObject` per second shows nothing in the log while `ProfileEvents.S3CopyObject` counts
them. Separate, small, and it made this problem harder to see than it needed to be.
