# MediaWiki history — every revision, page and user event of every wiki since 2001

Every revision, page and user event of every Wikimedia wiki since 2001 — around a thousand wikis, from
the English Wikipedia and Wikidata down to the smallest Wiktionary — as one wide, denormalized table.
This is the reconstructed history behind Wikistats: page moves and user renames have been resolved, so
each event carries both the historical and the present title or user name, and useful things have been
precomputed (whether a revision was reverted and by which one, the editor's edit count at the time, the
seconds since the previous revision of that page).

It is the historical counterpart to [`wikipedia_edits`](../wikipedia_edits/), which is the live
recent-changes stream. That stream has no archive — its Kafka retention is about twelve days — so this
is where anything older comes from.

- Source: https://dumps.wikimedia.org/other/mediawiki_history/ (TSV, bzip2), documented on
  [wikitech](https://wikitech.wikimedia.org/wiki/Data_Platform/Data_Lake/Edits/MediaWiki_history_dumps)
- Updates: monthly, and each update is a **full rebuild**. An edit made today can change an event from
  ten years ago — a revert, a page move, a user rename — so upstream republishes the whole history every
  month and warns that downloading only the new files produces inconsistent data. `update/run.sh`
  therefore reloads the entire snapshot into a staging table and swaps it in when it is complete;
  readers keep seeing the previous snapshot until then. Only the last two snapshots stay online.
- License: CC0 (edit metadata)

## Tables

| Table | Rows | Description |
|---|---|---|
| `mediawiki_history` | ~30 G | 78 columns: `wiki_db`, `event_entity` (revision/page/user), `event_type`, `event_timestamp`, and the `event_user_*`, `page_*`, `user_*` and `revision_*` groups, plus the `snapshot` it came from |
| `mediawiki_history_files` | ~2.9 k | one row per dump file loaded: snapshot, wiki, time range, bytes, rows. Provenance for readers, and the resume state for the loader |

`event_entity` says which kind of event a row is, and the field groups that do not apply to it are
empty; a `revision`/`create` row is one edit. Timestamps the dump leaves empty are `1970-01-01`, and
boolean columns it leaves empty are `false`.

## Size

The 2026-10 snapshot is 1,008 wikis and 2,898 files, 675 GB of bzip2. Compressed, `enwiki` alone is 129 GB in 309
monthly files, `wikidatawiki` 156 GB, `commonswiki` 102 GB, `dewiki` 24 GB, `frwiki` 20 GB (2026-08 figures). Loading it is a long job, so `populate` is resumable and can
be scoped:

```bash
MWH_WIKIS=enwiki lib/run.sh mediawiki_history populate           # one wiki
MWH_WIKIS=enwiki,dewiki,frwiki lib/run.sh mediawiki_history populate
MWH_SNAPSHOT=2026-08 lib/run.sh mediawiki_history populate       # pin a snapshot
MWH_RESTART=1 lib/run.sh mediawiki_history populate              # discard a half-finished build
```

`MWH_JOBS` files load at once (3 by default; bzip2 decompression is about one core and 6.5 MB/s of
input per file). Each is downloaded with a resumable `curl` and parsed by clickhouse-local, so at most
`MWH_JOBS` files - under 4 GB - sit on local disk at a time, and a dropped connection costs a resumed
download rather than a repair. Progress lives in the staging tables themselves
(`mediawiki_history_files_staging` records every file already loaded), so an interrupted run picks up
where it stopped. A file is marked in flight while it loads; a marker the next run finds means the
load was cut off, and its rows are deleted by key (the wiki and the file's time interval, checked
against the insert's own row count for every file) before it is loaded again. Nothing is swapped in
unless every listed file is recorded and the recorded row counts add up to the build table's.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table mediawiki_history mediawiki_history`.

## Example queries

See [`queries/`](queries/).
