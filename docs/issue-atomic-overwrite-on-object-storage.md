# Expose "overwrite is atomic" as a disk capability, and skip the temp-file dance on object storage

## Summary

Writing a metadata file to an object-storage disk currently costs three requests — a `PUT` of
a `.tmp` key, a `CopyObject` onto the final key, and a `DELETE` of the temp — because that is
the POSIX recipe for an atomic replace. On S3 and S3-compatible stores it is unnecessary: a
single `PUT` to an existing key *is* the atomic replace. Readers see the whole old object or
the whole new one, never a mixture, and an interrupted upload leaves the old object intact.

The proposal is a capability on `IDisk` — `supportsAtomicOverwrite()`, or whatever name fits
the existing `supports*` family — that a disk implementation answers for itself, and which
callers that only need "replace this file atomically" can branch on to write the final key
directly. Object-storage disks return true; local filesystem disks return false and keep the
rename.

## What it costs today

Observed on ClickHouse 26.11.1.705 against Cloudflare R2, publishing a database of 575 tables
onto an `s3_plain_rewritable` disk. Every table definition produced this sequence:

```
WriteBufferFromS3   db/<hash>/peeringdb_ix_prefixes.sql.tmp
copyS3File          db/<hash>/peeringdb_ix_prefixes.sql.tmp -> .sql
deleteFileFromS3    db/<hash>/peeringdb_ix_prefixes.sql.tmp
```

Counted from the trace log nineteen minutes into one such run: **764 object writes, 761 copy
operations, 1,928 deletes**. The whole phase took 27m53s to write 575 objects of a few hundred
bytes each, serially. Latency, not bytes: a `CopyObject` against R2 is a round trip of the
same order as the `PUT` it duplicates, and the `DELETE` is a third.

Removing the copy and the delete would take this from three mutating requests per file to one.

## Why a capability rather than a blanket change

Not every S3-compatible endpoint makes the same promise, and the guarantee has two parts that
are worth separating:

1. **Atomicity of the overwrite.** A `PUT` either replaces the object or does not; no reader
   observes a partial object. Multipart uploads keep this: the original stays visible until
   `CompleteMultipartUpload`.
2. **Read-after-write consistency for the overwrite.** AWS S3 has provided this since December
   2020; R2, GCS and most modern implementations do. Older or minimal S3 emulations may not.

A disk that cannot promise both must keep the rename, which is exactly what a per-disk flag
expresses and what a global setting would get wrong.

## Where it would apply

Anywhere the pattern "write to temp, rename over the target" is used for a file that is small
and whose only requirement is that readers never see it half-written:

- **Database engines.** `Atomic` and `Replicated` writing each table's `.sql` — the case
  measured above, and the one where the multiplier is largest because a publish rewrites every
  definition in the database at once.
- **Table engines.** Part metadata that is rewritten in place rather than appended:
  `txn_version.txt`, mutation and metadata files, `columns.txt` on a lightweight alter,
  `format_version.txt`.
- **`plain_rewritable` path-map entries.** `__meta/<hash>/prefix.path` is written once per
  directory created and has the same shape.

## Suggested shape

```cpp
/// True when a write to an existing path replaces it atomically, so that a caller
/// needing "replace this file" does not have to write a temporary and rename over it.
/// Object storage: a PUT to an existing key is atomic. Local filesystem: it is not.
virtual bool supportsAtomicOverwrite() const { return false; }
```

and at each call site, in place of write-temp-then-rename:

```cpp
if (disk->supportsAtomicOverwrite())
    writeFile(path);            /// one request
else
    { writeFile(tmp); moveFile(tmp, path); }
```

The fallback keeps every existing guarantee on every existing disk, so the change is additive
and each call site can be converted on its own.

## The other half: let one process write them concurrently

Removing two of the three requests is a 3x improvement on a serial sequence. The sequence
being serial is the other half, and it cannot be worked around from outside.

Sharding the statements across four `clickhouse local` processes writing to the same
`plain_rewritable` prefix is fast — 26 tables went from 2m29s to 40.7s — and silently wrong.
A cold reader then saw 7 of the 26 tables, because `plain_rewritable` names each directory
with a random string recorded in the path map, and four processes starting against an empty
prefix each invented their own name for the same logical `store/<uuid>/`:

```
prlxelarylicbuitilarropjjhqsllom    7 files
fdhgmirbajlqjluewtqiopyphvfsmgbp    7 files
nzrayojejsbkqptaobwctuosapmzkblg    6 files
venulbpjgvozyzjnagfjizukbnwaypdf    6 files
```

The path map points the logical directory at one of them; the other three are orphaned.
Deleting `__meta/snapshot.bin` does not recover it — the files are physically under prefixes
nothing refers to.

A single process has no such problem: it creates the directory once, holds the path map, and
could issue the per-file writes concurrently. Writing N independent small objects to object
storage is the canonical case for concurrency, and today it is one round trip after another.
Somewhere to start, in rough order of payoff:

- loading or storing a database's table metadata, which is N independent files;
- `plain_rewritable` path-map entries during bulk directory creation.

This is independent of the capability above and composes with it: three serial requests per
file becomes one, and then N of those run at once.

## How this was found

In the ClickHouse public datasets collection, where publishing the reader-facing database
rewrites 575 table definitions into a bucket and takes half an hour to move a few hundred
kilobytes. See `docs/why-publishing-is-slow.md` in that repository for the full timing
breakdown, including a separate finding — that `clickhouse local` enumerates the path map of
every configured `plain_rewritable` disk at startup, which cost a further 5m43s before any
query ran.
