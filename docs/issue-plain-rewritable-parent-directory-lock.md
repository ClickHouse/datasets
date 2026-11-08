# `plain_rewritable`: every write to a directory excludes every other, when hard links are on

## Summary

`PathLocks` is precise — two paths conflict only when one is an ancestor of the other, so
sibling files do not block each other — and the lock is deliberately held across object
storage I/O, which the commit path says in as many words:

> *Transactions on unrelated paths proceed concurrently, including their requests to the
> object storage, which may take a long time.*

But `addAffectedFilePath` puts the file's **parent directory** into the affected paths
whenever the disk has hard links enabled, and a parent is an ancestor of every sibling. So
with `enable_hard_links: 1`, writing N files into one directory is N mutually exclusive
transactions, each holding its lock for a round trip to S3.

```cpp
/// src/Disks/DiskObjectStorage/MetadataStorages/PlainRewritable/
///     MetadataStorageFromPlainRewritableObjectStorage.cpp

bool may_rewrite_directory_metadata = metadata_storage.hard_links_enabled;
if (!may_rewrite_directory_metadata)
{
    const auto & snapshot = uncommitted_state.getSnapshot();
    if (const auto directory_info = snapshot.getDirectoryRemoteInfo(directory))
    {
        may_rewrite_directory_metadata = directory_info->has_explicit_file_list;
        if (!may_rewrite_directory_metadata)
            if (const auto blob_key = getBlobKeyIfExists(snapshot, normalized_path))
                may_rewrite_directory_metadata = snapshot.getBlobLinkCount(*blob_key) > 1;
    }
}

if (may_rewrite_directory_metadata)
    affected_paths.push_back(directory.string());
```

Note the asymmetry. The `!hard_links_enabled` branch is **precise**: it looks at whether the
directory is actually in the explicit form and whether the blob is actually shared. The
`hard_links_enabled` branch is a **blanket yes** — it does not ask either question.

## Why the blanket is defensible, and why it is still too wide

The reason given is sound: in the explicit form, a directory's `prefix.path` lists all of its
files, so two concurrent rewrites would lose one of them — and with hard links enabled an
operation can *switch* a directory into the explicit form, which you cannot know before doing
it.

But the operations that can cause that switch are the ones that create a link or share a
blob. Creating an ordinary new file with a fresh blob is not one of them, and that is the
overwhelming majority of metadata writes: every `createMetadataFile` during a bulk attach,
every part committed by a merge. Those are paying for a hazard they cannot cause.

A narrower condition would be something like "this operation may create a link or share a
blob", decided per operation, rather than "this disk permits links", decided per disk.

## Measured

Writing 575 table definitions — the ClickHouse public-datasets collection publishing its
reader-facing database into one directory on Cloudflare R2, ClickHouse 26.11.1.705.

A reduced case of 26 tables, eight concurrent connections to one server:

| | |
|---|---|
| one `clickhouse local`, serial | 2m29s |
| 8 connections, `enable_hard_links: 1` | 1m48s |
| 8 connections, `enable_hard_links: 0`, fresh prefix | **1m00s** |

With hard links on, the warning line for each attach appears every 3.7 s with no overlap.
With them off against a fresh prefix, every 2.1 s.

## An unresolved second effect

Turning hard links off did **not** reproduce that gain on the real bucket: the full 577-table
publish still completed one attach every 3.6 s. Eight server threads were demonstrably busy
at once, so the statements were concurrent — each one had simply become about ten times
slower, for no net change.

So there is a second point of contention that this document does not explain. It is not the
explicit file list: the `prefix.path` objects under that prefix are 47 bytes, far too small
to hold a list of 577 names. A plausible candidate, not verified, is the per-disk snapshot
writer — `PlainRewritableSnapshotWriter`, 360-390 ms an execution in the trace, rewriting the
whole directory map outside the path locks on every layout change.

Anyone picking this up should measure that before assuming the parent-directory lock is the
whole story. It demonstrably is not.

## See also

- `docs/issue-atomic-overwrite-on-object-storage.md` — the other half: a metadata write is
  `PUT .tmp`, `CopyObject`, `DELETE .tmp`, where object storage only needs the `PUT`.
- `docs/why-publishing-is-slow.md` — the timings and the failed attempt at process-level
  parallelism, which is unsafe for an unrelated reason.
