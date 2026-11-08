# Bluesky repositories — the network as state rather than stream, from account archives

The AT Protocol network as *state* rather than as a stream: every record a sampled set of accounts
still holds — posts, likes, follows, blocks, lists, profiles — reconstructed from their repository CAR
files.

This is the complement to [`bluesky`](../bluesky/) and [`jsonbench`](../jsonbench/), which are firehose
captures and therefore begin the day a collector was switched on. A repository goes back to the
account's first post. What it cannot show you is deletion: a record removed by its author is simply not
there, and the firehose datasets are the only place the removal is visible.

- Source: `com.atproto.sync.listHosts` on the relay, then `listRepos` and `getRepo` on each PDS
- Updates: none scheduled; rerun the populate to extend or refresh the mirror
- The data is public under the AT Protocol. These are people's posts: treat them accordingly.

## Tables

| Table | Rows | Description |
|---|---|---|
| `bluesky_car_records` | ~1.6 B at a full mirror | one record: `did`, `collection`, `rkey`, `cid`, `created_at`, and `record` as `JSON` |
| `bluesky_car_repos` | one per repository | the manifest: `did`, `pds`, `rev`, `head`, `car_bytes`, `record_count`, `fetched_at`, `error` |

`at://<did>/<collection>/<rkey>` addresses a record, so those three columns are its identity and the
sort order is `(collection, did, rkey)`.

## How it works

Three calls, no directory lookups:

1. `com.atproto.sync.listHosts` on the relay lists every PDS with its account count — currently about
   1,000–2,000 active hosts holding ~21 M accounts, most of them on Bluesky's own fleet plus a long
   tail of self-hosted servers.
2. `com.atproto.sync.listRepos` on each host gives the DIDs that host holds.
3. `com.atproto.sync.getRepo` on the same host returns the repository as a CAR file.

A CAR is a bag of DAG-CBOR blocks plus a root. The root is a commit whose `data` points at the Merkle
Search Tree mapping `collection/rkey` to record CIDs, and walking that tree is what turns the bag into
records — decoding the blocks alone would give you the record bodies but lose their keys. Parsing is
cheap: a 69 MB repository of 171,581 records decodes in about half a second.

## Scale

There are over 20 million repositories across ~1,000–2,000 hosts, and `populate/run.sh` takes all of
them: roughly 0.7 TB to download and ~1.6 B records, which is a job of months rather than hours. It is
safe to interrupt and rerun, and `BLUESKY_CAR_REPOS` stops it early if a sample is all you want:

```bash
BLUESKY_CAR_REPOS=200000 ./bluesky_car/populate/run.sh
```

Hosts are visited round-robin so the sample spans the network rather than draining one PDS, and each
host is asked for at most `BLUESKY_CAR_PER_HOST` (2) repositories at a time. The run is resumable: it
asks `bluesky_car_repos` which DIDs it already holds, so raising the number and running again extends
the mirror instead of redoing it. Failures are recorded in the manifest with their error rather than
dropped, so a gap in coverage is visible rather than silent.

Records stream into the writer as they are parsed; the manifest is loaded afterwards, so a repository
is only marked mirrored once its records have landed. A chunk that is interrupted between the two goes
back on the queue and is retried, rather than leaving records that no manifest row claims — the
enumerator keeps the chunk it handed out in `inflight.jsonl` and the loader deletes that file only once
the manifest is in.

## Duplicates

A repository that is fetched twice — after an interruption, or on a later pass — contributes its
records twice, which is why the table is a `ReplacingMergeTree` keyed on `(collection, did, rkey)`.
Merges collapse those, but they are capped at 2 GiB a part, so across parts the duplicates persist:
expect a few per cent of the rows to be repeats of a key, and use `FINAL` when an exact count matters.

```sql
SELECT count() FROM bluesky_car_records FINAL;   -- exact, and much slower
```

Aggregates over the whole table are fine without it, with the caveat that a duplicated repository is
counted twice in them rather than a random 7% of rows being.

A record whose body is not a map — the protocol says it should be one, but a repository can commit a
string or a list under a record key — is stored as `{"$nonObject": <the value>}`, since a `JSON`
column holds objects. `WHERE record.$nonObject IS NOT NULL` finds them.

A handful of rows carry `pds = '(reconstructed)'`. Those are repositories mirrored before that
guarantee existed, whose manifest rows were rebuilt from the records themselves: the records are
present and `record_count` is accurate, but the host, revision and CAR size were lost.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table bluesky_car_records`.

## Example queries

See [`queries/`](queries/).
