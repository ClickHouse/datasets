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
| `mediawiki_history_files` | ~5 k | one row per dump file loaded: snapshot, wiki, time range, bytes, rows. Provenance for readers, and the resume state for the loader |

`event_entity` says which kind of event a row is, and the field groups that do not apply to it are
empty; a `revision`/`create` row is one edit. Timestamps the dump leaves empty are `1970-01-01`, and
boolean columns it leaves empty are `false`.

## Size

The 2026-08 snapshot is 1,014 wikis and about 5,000 files. Compressed, `enwiki` alone is 129 GB in 309
monthly files, `wikidatawiki` 156 GB, `commonswiki` 102 GB, `dewiki` 24 GB, `frwiki` 20 GB — the whole
snapshot is over half a terabyte of bzip2. Loading it is a long job, so `populate` is resumable and can
be scoped:

```bash
MWH_WIKIS=enwiki lib/run.sh mediawiki_history populate           # one wiki
MWH_WIKIS=enwiki,dewiki,frwiki lib/run.sh mediawiki_history populate
MWH_SNAPSHOT=2026-08 lib/run.sh mediawiki_history populate       # pin a snapshot
MWH_RESTART=1 lib/run.sh mediawiki_history populate              # discard a half-finished build
```

The writer reads the files straight from `dumps.wikimedia.org` with `url()`, which decompresses bzip2,
so almost no local disk is needed. Progress lives in the staging tables themselves
(`mediawiki_history_files_staging` records every file already loaded), so an interrupted run picks up
where it stopped. The data goes in before its marker, so a run killed in the middle of a file re-loads
that one file; `MWH_RESTART=1` starts clean if that matters.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table mediawiki_history mediawiki_history`.

## Example queries

See [`queries/`](queries/).
