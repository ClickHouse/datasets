# Crossref — the metadata behind DOIs: every article, chapter, preprint and dataset

The metadata behind DOIs. Every journal article, book chapter, preprint, dataset, dissertation,
standard and peer review that a publisher has registered with Crossref — titles, authors, venues,
dates, funders, licences, and the reference lists that make it a citation graph. It is the closest
thing to an index of the scholarly record, and it is CC0.

- Source: https://api.crossref.org/ (REST API) and the annual public data file, https://doi.org/10.13003/nggf-vt1j
- Updates: daily, by index date — Crossref reindexes a work whenever its publisher redeposits it
- License: CC0 1.0 — Crossref places the metadata in the public domain

## Tables

| Table | Rows | Description |
|---|---|---|
| `crossref_works` | ~186 M | one registered DOI: `type`, `title`, `container_title`, `publisher`, `member`, `published`/`created`/`deposited`/`indexed`, `issn`/`isbn`, `authors` (with ORCID and affiliations), `reference_count`, `is_referenced_by_count`, `license`, `funders`, `abstract` |
| `crossref_references` | ~2 B | one citation from a work's reference list: `doi` of the citing work, `sequence`, `ref_doi` of the cited work where it was deposited as a DOI, and the free-text `unstructured`/`article_title`/`journal_title`/`year`/`author` for everything else |

Both are `ReplacingMergeTree` — `crossref_works` on `indexed`. Publishers revise deposits
indefinitely: a title is corrected, an ORCID is added, a licence changes, and Crossref returns the
same DOI with a later `indexed` time. Use `FINAL` when a query must not see a superseded version.

`doi` and `ref_doi` are lowercased, so `crossref_references` joins to `crossref_works` on either side
without normalising first — that is what
[`queries/05_citation_graph.sql`](queries/05_citation_graph.sql) does.

## Loading it

Crossref asks bulk consumers to take the annual public data file rather than walk the API, and that is
the only practical way to get all 186 M works: 197 GB in 33,402 gzipped JSONL shards, distributed by
BitTorrent through Academic Torrents (free) or from the requester-pays bucket
`s3://api-snapshots-reqpays-crossref/` (about $18 of egress). Fetch it however suits the host, then:

```bash
CROSSREF_DATA_FILE=/path/to/shards ./crossref/populate/run.sh
```

Without it, the loader uses the REST API, bounded by publication date and defaulting to everything
published in 2024 — 9.0 M works and 202 M references, which takes about an hour and a half:

```bash
CROSSREF_FROM=2015-01-01 CROSSREF_UNTIL=2024-12-31 ./crossref/populate/run.sh
```

A cursor cannot be parallelised within one filter, so the fetcher splits the window into months and
runs eight at a time, each writing its own JSONL file. The month boundaries overlap by a day, so about
a sixth of the rows arrive twice; `ReplacingMergeTree` collapses them, but only when the parts holding
them are merged, so a freshly loaded table reads high until that happens — `FINAL`, or an `OPTIMIZE`,
settles it. An interrupted run resumes at month granularity, and because the tables are
`ReplacingMergeTree`, reloading anything costs time and nothing else.

The fetcher identifies itself so that Crossref puts it in the polite pool, which has its own rate
limit; `CROSSREF_UA` overrides the address it sends.

## Notes on the metadata

- `published` is `Nullable(Date32)`. Crossref's dates are `[year]`, `[year, month]` or
  `[year, month, day]` depending on what the publisher deposited, so month and day default to 1 and
  the column is NULL when there is no year at all.
- `subject` was withdrawn from the API in 2024. It is still populated on older works and empty on
  newer ones, which makes it useless for anything comparative.
- Depositing a reference list is optional and depositing it with DOIs is a further step, so
  `crossref_references` is uneven by publisher — see
  [`queries/07_open_references.sql`](queries/07_open_references.sql). `reference_count` is the
  publisher's declaration and can exceed the rows actually present.
- `is_referenced_by_count` counts citations Crossref knows of across the whole corpus, so it is
  meaningful even when only a slice is loaded — unlike a count taken from `crossref_references`.
- `abstract` is JATS XML where a publisher deposited one, roughly a fifth of journal articles.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table crossref_works`.

## Example queries

See [`queries/`](queries/).
