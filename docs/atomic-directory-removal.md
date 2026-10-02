# `plain_rewritable`: part removal copies every blob before deleting it

> **Fixed upstream.** [ClickHouse#123303](https://github.com/ClickHouse/ClickHouse/pull/123303) was
> merged on 2026-10-02 and closes
> [#123275](https://github.com/ClickHouse/ClickHouse/issues/123275). It adds
> `IDisk::prefersRecursiveRemoval()`, returns true from `DiskObjectStorage` when the metadata storage
> is `PlainRewritable`, and lets `DataPartStorageOnDiskBase::clearDirectory` take the recursive path
> on those disks. Four lines of substance plus a stateless test.
>
> Measured on this writer, 26.10.1.1101 against 26.10.1.1281, same backlog, same hardware:
>
> | | before | after |
> |---|---|---|
> | `CopyObject` during part cleanup | 6.4/s sustained | **0** |
> | objects deleted per second (census disks) | 4.7/s | **~28/s** |
> | delete requests for 5,071 objects | thousands | **1** |
> | copies over a 40-minute startup | ~15,000 projected | **84** |
>
> The second fix this document proposes - stopping `UnlinkMetadataFileOperation` from copying the
> blob at all - is *not* in that PR, and still applies to every other caller that unlinks a single
> file. The rest of this document is kept as written for that reason.

An issue description, ready to hand over. Source references are to `master` at `c4900c0`; the
measurements are from ClickHouse 26.10.1.1101 against Cloudflare R2, on a writer holding 140 tables
across 85 `plain_rewritable` disks. Sequel to
[plain-rewritable-commit-lock.md](plain-rewritable-commit-lock.md).

## The finding

Removing a MergeTree part from a `plain_rewritable` disk **copies the entire contents of every file
in the part** to a temporary key, deletes the original, and later deletes the copy. A part is
removed by moving its own data across object storage first.

This is not the directory rename. `MoveDirectoryOperation` is cheap and does exactly what
`plain_rewritable` was designed to do - it rewrites the path-to-prefix mapping and touches no data.
The copy is in the per-file unlink path, and it is there to make the operation undoable:

`src/Disks/DiskObjectStorage/MetadataStorages/PlainRewritable/MetadataStorageFromPlainRewritableObjectStorageOperations.cpp`,
`MetadataStorageFromPlainObjectStorageUnlinkMetadataFileOperation::execute()`:

```cpp
remote_source_path = layout->constructFileObjectKey(directory_remote_path_from, normalized_path_from.filename());
remote_tmp_path    = layout->constructFileObjectKey(PlainRewritableLayout::ROOT_DIRECTORY_TOKEN, getRandomASCIIString(16));

blob_removal_attempted = true;

object_storage->copyObject(StoredObject(remote_source_path), StoredObject(remote_tmp_path), ...);   // <- full data copy
object_storage->removeObjectIfExists(StoredObject(remote_source_path));

fs_tree->removeFile(path);
```

`undo()` copies it back; `finalize()` deletes the temporary. So unlinking one file costs **one full
copy of the blob plus two deletes**, and all of it runs under the single mutex that serialises every
metadata write to that disk. For a wide part this is a multipart copy of gigabytes - we have seen
`performMultipartUploadCopy` on the removal path for a 77 GiB part.

A listing of the bucket confirms the rename is not involved: a disk in the middle of removing tens of
thousands of parts has **no `delete_tmp_` keys at all** among its 914,465 objects. Object keys are
constructed from the directory's remote prefix rather than from the local path, so renaming a part in
the metadata tree leaves the key space untouched - which is precisely why the rename is cheap and the
unlink is not.

## Why this path is taken at all

`src/Storages/MergeTree/DataPartStorageOnDiskBase.cpp`, `clearDirectory()`:

```cpp
if (checksums.empty() || incomplete_temporary_part)
{
    disk->removeSharedRecursive(fs::path(dir) / "", ...);   // the cheap path
    return;
}
/// otherwise, the "fast path" by listing files
...
disk->removeSharedFiles(request, !can_remove_shared_data, names_not_to_remove);
disk->removeDirectory(dir);
```

The comment calls the per-file branch the fast path, and on a local filesystem it is: it avoids a
directory listing and unlinks only files it knows about. On `plain_rewritable` it is the slow path by
a factor of one data copy per file, and it is the branch taken for every normal part, because a
normal part has checksums.

The recursive branch is not a fallback to tolerate - it is already the right implementation.
`MetadataStorageFromPlainObjectStorageRemoveRecursiveOperation` moves the directory to a temporary
name in metadata, drops the subtree from the tree, and then in `finalize()` collects every object
beneath it into one `StoredObjects` and issues a single `removeObjectsIfExist`. No copies, one bulk
delete, undo is just undoing the metadata move. It is what an atomic directory removal should look
like, and it exists.

## What it costs

A backlog on one disk, with ten loader processes writing to it:

| | |
|---|---|
| outdated parts awaiting removal | **41,261** (26,662 on one table, 12,774 on another) |
| `S3CopyObject` | 3.2/s, sustained |
| `Delete` on the busiest disk | 4.7/s |
| oldest `INSERT` queued behind cleanup | **1 h 38 min** |
| threads in `MetadataStorageFromPlainRewritableObjectStorageTransaction::commit` | 137 |

Nothing was stuck; removal was progressing the whole time at the three to ten object operations a
second this storage sustains under that mutex. The same bucket accepts 1,000 keys in one
`DeleteObjects` call and takes 300 MB in under two seconds, so neither R2 nor the network is the
limit - the limit is that removal is per-file, each file costs a copy, and it is all serialised.

## Two fixes, independent of each other

**1. Choose the recursive path when the disk prefers it.** The cheapest change: give `IDisk` a
capability - `prefersRecursiveRemoval()`, or expose it as a property of the metadata storage - and
have `clearDirectory()` consult it before deciding. `plain_rewritable` answers true, local disks keep
today's behaviour. No new operation needs writing; `removeSharedRecursive` already does the right
thing.

What is lost is the checksum-driven file list, which deletes only expected files and logs unexpected
ones. That check has value and the issue should say whether it is kept as a verification mode, moved
behind a setting, or dropped for disks where it is unaffordable.

**2. Stop copying the blob in `UnlinkMetadataFileOperation`.** Deeper and more valuable, because the
per-file path will still be reached through other callers. The copy exists so `undo()` can put the
file back, but undo does not require the data to have been moved - it requires the data not to have
been *destroyed* yet. Removing the metadata entry in `execute()` and deferring the object deletion to
`finalize()` gives the same guarantee for one delete and no copies.

The constraint to work around is that the object key is a pure function of the path
(`constructFileObjectKey(directory_remote_path, filename)`), so the key is not free again until the
object is actually gone. That matters only when the same path is rewritten inside the same
transaction, which is worth detecting rather than paying for on every unlink.

## Acceptance

A benchmark that removes N parts from a `plain_rewritable` table and reports wall clock, S3 requests
by type, and mutex hold time. The numbers above are the baseline. Fix 1 alone should take
`S3CopyObject` on the removal path to zero and turn N per-file deletes into one bulk call.

## Aside: copies are invisible in `system.blob_storage_log`

`blob_storage_log` records only `Upload`, `Delete`, `MultiPartUploadCreate`, `MultiPartUploadWrite`
and `MultiPartUploadComplete`. There is no event type for a copy, so a disk doing 3.2 `CopyObject`
per second logs nothing while `ProfileEvents.S3CopyObject` counts them. Separate and small, but it
is why this took a detour to find.
