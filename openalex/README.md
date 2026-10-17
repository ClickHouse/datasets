# OpenAlex — the scholarly record as a graph

Every paper, preprint, book, dataset and thesis OpenAlex knows about, the people who wrote them,
the journals that published them, the institutions that paid for them, and the 5.5 billion
citations between them. OurResearch built it as the open successor to Microsoft Academic Graph
after Microsoft shut that down, and placed the whole thing in the public domain.

- Source: the quarterly snapshot at `s3://openalex/data/parquet/` —
  [docs](https://help.openalex.org/access/snapshot/). Anonymous: no credentials, no requester-pays
- Release loaded: **2026-10-14** — 586,176,148 records, 800.89 GB of Parquet
- Updates: checked weekly; OpenAlex releases quarterly
- License: **CC0 1.0.** OpenAlex places the data in the public domain and asks only for attribution
  as a courtesy

## Tables

| Table | Rows | Description |
|---|---|---|
| `openalex_works` | 464,765,485 | one work: title, venue, topic, open-access status, counts |
| `openalex_references` | ~5.5 billion | one citation edge, citing work → cited work |
| `openalex_authorships` | ~1.6 billion | one (work, author) pair with its institutions |
| `openalex_abstracts` | ~390 million | abstracts, as the inverted index OpenAlex publishes |
| `openalex_authors` | 101,066,311 | disambiguated authors, with ORCID where one is known |
| `openalex_sources` | 268,629 | journals, repositories, conference and book series |
| `openalex_institutions` | 143,455 | universities, labs, hospitals and companies, keyed to ROR |
| `openalex_topics` | 4,516 | the topic → subfield → field → domain hierarchy |
| `openalex_publishers` | 10,713 | publishers, with the lineage that says who owns whom |
| `openalex_funders` | 41,799 | funding bodies, keyed to ROR and Crossref |
| `openalex_files` | ~3,000 | the load ledger, one row per source file per target table |

## Why it is split into eleven tables

`works` is 744 GB of the 800 GB snapshot, and most of that is three nested arrays: the reference
list, the authorships, and the abstract. Keeping them in one table would make every query pay for
the parts it does not want, so they live beside it and join on `id`.

The split costs nothing to build, because Parquet is columnar and ClickHouse prunes. Measured
against one 1,020 MiB works file:

| read | S3 bytes |
|---|---|
| `id` only | 7.04 MiB |
| `id` + `referenced_works` | 49.21 MiB |
| `id` + `abstract_inverted_index` | 362.12 MiB |
| everything | 1020.37 MiB |

Four passes over the same file, each asking for different columns, together move about what one
full read moves. And a reader who never opens `openalex_abstracts` never pays for the 36% of the
corpus that is abstracts.

## Ids are numbers, not URLs

OpenAlex identifies everything by URL — `https://openalex.org/W2741809807`. The tables store
`2741809807`. The prefix letter is the entity type and is constant within a table, so keeping the
URL would be thirty bytes per row to repeat a constant; on a 5.5-billion-row citation table that
is the difference between a join that fits in memory and one that does not. To link back, prepend
`https://openalex.org/W` (or `A`, `S`, `I`, `T`, `P`, `F`).

One trap, handled in the loader: topic ids look like `/T10633` but the subfield, field and domain
ids inside them look like `/subfields/2210` — no letter. The parse takes the trailing digits, which
is correct for both.

## What it answers that Crossref does not

This collection already has [`crossref`](../crossref/), and the two are not the same thing.
Crossref is the DOI registry: it holds what publishers *registered*, and a reference has a DOI only
if the publisher deposited one. OpenAlex is a curated graph over everything it can find — including
works with no DOI at all, repository preprints, theses, and journals that never registered — and it
resolves both ends of every citation to its own ids.

```sql
-- The open access transition, across the whole corpus.
SELECT publication_year AS year, count() AS works,
       round(countIf(is_oa) / count(), 3) AS oa_share
FROM datasets.openalex_works
WHERE publication_year BETWEEN 2000 AND 2025 GROUP BY year ORDER BY year;
```

More in [`queries/`](queries/): the most cited works counted from the graph itself rather than from
the published counts, one institution's output through its authorships, the topic hierarchy, and
how to turn an inverted index back into an abstract.

## Abstracts are an inverted index, not text

OpenAlex publishes abstracts as `{"Despite":[0],"growing":[1],"interest":[2,45], …}` — each word
and the positions it occupies. That is a deliberate choice on their side: the word positions are
facts about the text rather than the text, which is what lets them distribute it.

The table stores it as published. Reconstructing the prose is a sort by position, and
[`queries/05_abstract_text.sql`](queries/05_abstract_text.sql) is the runnable version. It is not
reconstructed on load because the reconstruction is lossy about whitespace, and because term
positions — which is most of what an inverted index is for — would have to be rebuilt by anyone who
wanted them.

## A snapshot cannot be diffed

The source is partitioned by `updated_date`, so a work appears exactly once per release, in the
partition for the day OpenAlex last touched it. Nothing needs deduplicating.

But it also means an update is not a matter of reading the new partitions. A work edited since the
last release moves to a new `updated_date` and its old row is simply *absent* from the new
snapshot — there is no tombstone, and the `merged_ids` feed that used to carry deletions is frozen
in `legacy-data/`. Loading only what is new would accumulate every superseded version of every
edited work, and nothing would ever remove the old one.

So a new release is a full reload, and the update script empties the tables before starting it.
That is a real trade-off: for the day or so the reload takes, the tables are incomplete rather than
stale. The alternative is a staging copy and an atomic swap, which needs twice the storage of a
465-million-row table plus a 5.5-billion-row one, and on object storage the swap is a per-file
`CopyObject` that would run for hours. Once a quarter, a few hours of a visibly-growing table is
the better trade — and `OPENALEX_KEEP=1` skips the truncate if you disagree.

## Loading

```
OPENALEX_JOBS=4 openalex/populate/run.sh                 # everything, small entities first
OPENALEX_ENTITIES="topics sources" openalex/populate/run.sh
OPENALEX_ONLY=openalex_references openalex/populate/run.sh
```

The unit of work is one (file, target table) pair, which is also how the ledger is keyed: the
abstracts pass over a works file moves five times the bytes of the references pass, and losing one
should not mean redoing the other. About 3,000 pairs in total, of which 7,592 are works.

`openalex_works` is partitioned by decade of publication rather than by the source's
`updated_date`, which is an artefact of OpenAlex's pipeline and useless to a reader. A decade
rather than a year because the corpus starts in the 1500s, and because the load unit is a file that
spans every decade, so the partition cannot be the unit of recovery anyway — `drop_parts_of`
handles that.

Nothing is mirrored to R2. The source is a public S3 bucket in us-east-1 with no egress conditions,
which is already a better mirror than ours would be.
