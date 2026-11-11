# Wikidata — 124 million things, 1.5 billion statements about them, and the sources

The structured half of Wikipedia: a database of everything Wikimedia has an article about and a
great deal it has not, written as statements in a vocabulary of twelve thousand properties, in
four hundred languages, with a citation on most of it. CC0, in full, as one dump.

- Source: [dumps.wikimedia.org/wikidatawiki/entities](https://dumps.wikimedia.org/wikidatawiki/entities/)
  — `latest-all.json.bz2`, 96.6 GiB of bzip2 holding **1.75 TB** of JSON
- Coverage: **every item and property**, 124 million entities. Lexemes are a separate dump and
  are not here
- Updates: weekly, Monday 02:00 UTC, replacing every table
- Licence: **CC0**. Wikimedia waives copyright on structured data in exactly the namespaces this
  dump contains

## The model, in four sentences

An **entity** is a thing: `Q42` is Douglas Adams, `Q64` is Berlin. A **property** is a kind of
relationship, and properties are entities too: `P31` is "instance of", `P569` is "date of birth".
A **statement** says one thing about one entity — `Q42 P31 Q5`, Douglas Adams is a human — and it
can carry **qualifiers** that narrow it (as of 2020, from 1961 until 1982) and **references**
that say where it came from.

That is the whole schema, and the six tables here are that sentence normalised.

## Tables

| Table | Rows | What it is |
|---|---|---|
| `wikidata_entities` | 124 M | one row a thing, **with its English label and description** and the size of everything else |
| `wikidata_claims` | ~1.5 B | **every statement**: entity, property, value, rank |
| `wikidata_terms` | ~2 B | every label, description and alias, in every language |
| `wikidata_references` | ~2 B | where each statement says it came from |
| `wikidata_qualifiers` | ~0.4 B | what narrows each statement — as of when, from when until when |
| `wikidata_sitelinks` | ~95 M | which page on which wiki each entity is about |
| `wikidata_dumps` | — | the loader's ledger: which dump each table came from |

They join on `entity`, and the snak tables join to `wikidata_claims` on `(entity, statement)`.
The property vocabulary is in `wikidata_entities` itself — join `claims.property` to
`entities.id` to turn `P31` into "instance of".

## `value` is the column to filter on

Every value column in the three snak tables is the same twelve columns, and the first of them
does nine jobs:

```sql
SELECT count() FROM wikidata_claims WHERE property = 'P31' AND value = 'Q5'
```

That is every human. `value` carries the canonical text of the value whatever its type — the
Q-id for an entity, the string for a string, the amount for a quantity, the ISO timestamp for a
time. The typed columns beside it (`amount`, `unit`, `latitude`, `longitude`, `time_precision`,
`language`) are there when you need arithmetic rather than equality.

## `mul` is where the names went

Wikidata added the `mul` language code in 2024 for labels that are the same in every language —
a person's name, a chemical formula, a catalogue number — and moved them out of the per-language
entries. **20.8 million entities have a `mul` label and 10.7 million of those have no `en` label
at all**, Douglas Adams among them: `Q42` has no English label and `mul` holds "Douglas Adams".

`wikidata_entities.label` falls back to `mul` for exactly this reason, so it is populated where
you expect. `wikidata_terms` keeps the source's own structure, so a query there that filters
`language = 'en'` loses them and will quietly under-count by millions.

## Three traps, and they are the whole difficulty of using Wikidata

**`rank` is not a quality score.** `deprecated` does not mean "low confidence", it means *known
to be wrong and kept on purpose* so that a source repeating it can be contradicted. `preferred`
marks the value to use when several compete — the current population, not the one from 1990.
A query that wants "the" value should take `preferred` if any exist and `normal` otherwise; one
that aggregates over everything silently includes values Wikidata has explicitly disowned.

**A date's precision is part of the date.** Times are stored as full ISO timestamps whatever is
actually known, so a year-only date arrives as `+1952-01-01T00:00:00Z` with `time_precision = 9`.
The month and the day are padding. `WHERE toMonth(...) = 1` over dates of birth finds every
person whose birth year is known and nothing else. Check `time_precision`: 9 is a year, 10 a
month, 11 a day.

**`snaktype` distinguishes three things.** `value` is a value; `somevalue` means "this has one
and nobody knows what it is" (a father, for a person whose paternity is unrecorded); `novalue`
means "there is none, and that is a claim rather than a gap" (no children). Only `value` rows
have anything in `value`, and counting rows without filtering on it counts assertions of
ignorance as facts.

## The references are mostly machines citing machines

Two billion rows, a third of this dataset, and the honest summary is that most of it is
provenance of a mechanical kind. `P143` ("imported from Wikimedia project") with a value of
`Q328` means a bot copied the claim out of an English Wikipedia infobox — which is weaker than
it looks, because that infobox may itself have been filled from Wikidata.

A reference block containing `P248` ("stated in") or `P854` ("reference URL") was cited to
something outside the movement, and that is the filter worth knowing. `block` numbers the blocks
of a statement from 1: one block is one source, and its rows read together are one footnote.

## What is not here

**Wikidata's statement GUIDs.** Every statement has an identifier like
`Q42$F078E5B3-F9A8-480E-B7AC-D97778CBBEF9`, and keeping it would cost 22 GB — 44% of the claims
table — for an opaque string almost no analytical query touches. `(entity, statement)` identifies
a row instead, where `statement` is the index of the statement within its entity in dump order.
It is stable within one dump and not across dumps; the GUID is still available from Wikidata's
API if you need to cite one.

**Lexemes**, which are published as a separate 468 MB dump. **Redirects** between entities, which
the JSON dump omits. **`altitude` on coordinates** (always null in Wikidata), and `timezone`,
`before` and `after` on times (zero on all but a handful of values).

## Joining to the rest of the collection

`wikidata_sitelinks` is the bridge. `site = 'enwiki'` with `title` joins to
[`wikipedia`](../wikipedia/) on `(wiki, title)` — so a property of an entity becomes a property of
an article, and the other way round. `site = 'commonswiki'` reaches Commons.

Through [`mediawiki_history`](../mediawiki_history/) you can get at who edited what, and through
[`wikistat`](../wikistat/) at how often anyone read it.

## How it is loaded, and why from a mirror

`dumps.wikimedia.org` serves this host at **5 MB/s** and answers a second concurrent request with
`429 Too Many Requests`, which would make the download alone six hours a week. The mirror at
`dumps.wikimedia.your.org` — one of the mirrors Wikimedia lists — serves the same bytes at
**190–250 MB/s**, nine minutes, and does not put the load on Wikimedia. Before anything is
downloaded the mirror's `Content-Length` is checked against the origin's, so a mirror that has
fallen behind or truncated a file cannot be mistaken for a good one.

1.75 TB does not fit on the disk beside anything else, so nothing is decompressed whole:
`lbzip2` streams it at about 900 MB/s, `dd` cuts line-aligned chunks of 8 GB, and each chunk is
read six times — once per table — and deleted before the next is cut. Peak disk is one chunk.
Six passes over bytes already in page cache cost only the JSON parse, which is what ClickHouse
is fast at: 216 chunks in just under two hours, resuming at the chunk it reached.

The 18x compression is worth knowing if you plan your own run from a sample. The first few
hundred megabytes of the dump compress at 9.6x — they are the low-numbered items, which are
large and various — and the rest is scholarly-article items whose structure repeats almost
exactly. A plan built on the head of the file underestimates the whole by half.

## See also

- [`wikipedia`](../wikipedia/) — the prose, in every language, joined through `wikidata_sitelinks`
- [`mediawiki_history`](../mediawiki_history/) — every revision of wikidatawiki, including these
  entities, as events rather than as content
- [`dbpedia`](../dbpedia/) — the older attempt at the same idea, extracted from Wikipedia
  infoboxes rather than edited directly
- [`geonames`](../geonames/) — place names, which `P1566` links Wikidata items to
