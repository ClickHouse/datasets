# Wikipedia — every page of every language, including the ones readers never see

The full text of all 364 Wikipedias, in every namespace: articles, the talk pages where the
arguments happened, user pages, the templates that generate half of what a reader sees,
categories, Lua modules, and the project pages where the rules are written.

- Source: [Wikimedia dumps](https://dumps.wikimedia.org/), the `pages-meta-current` XML export
- Coverage: **364 open Wikipedias**, 148 GB compressed in 607 files
- Updates: new wikis monthly; a full refresh is deliberate, see below
- License: **CC BY-SA 4.0**, parts additionally GFDL — unlike most of this collection, the
  license asks something of you

## Tables

| Table | Description |
|---|---|
| `wikipedia` | one page: title, namespace, the current revision and its wikitext |
| `wikipedia_namespaces` | what each namespace is called, per wiki |
| `wikipedia_files` | the loader's ledger, one row a dump file |

## `pages-meta-current`, not `pages-articles`

That is the whole point of this dataset. The articles dump is the one everybody loads and it
is 56% of the pages; the rest is what makes a wiki a wiki.

| namespace | what it is |
|---|---|
| 0 | articles |
| 1, 3, 5, … | the talk page of each namespace — where the disputes are |
| 2 | user pages |
| 4 | the project namespace: policies, guidelines, deletion debates |
| 6 | file description pages |
| 10 | templates — unexpanded in the article source, so you need these to know what a page says |
| 14 | categories |
| 828 | Lua modules, `model = 'Scribunto'` |

Join `wikipedia_namespaces` for the local name: namespace 14 is `Category` on the English
Wikipedia, `Categoria` on the Corsican, `Kategorie` on the German. The numbers are the same
everywhere; the names are not.

## It is wikitext, not HTML

`text` is the source a contributor typed, with templates unexpanded — `{{Infobox person
|name=…}}` rather than the table a reader sees. That is what the dump publishes and it is
the right thing to store: expansion is lossy, version-dependent, and enormously larger.

If you want rendered output instead, Wikimedia publishes Enterprise HTML dumps separately.

## A snapshot, and why it stays one

`dump_date` records which run each wiki came from, and the dates differ by days because
Wikimedia dumps the wikis on a rolling schedule — the loader takes each wiki's newest run
whose `metacurrentdump` reports `done`.

There is one dump per wiki here, not an archive of dumps. The update adds wikis and files
that are missing; it does not refresh a wiki whose dump has moved on, because the table is
keyed on `(wiki, namespace, title)` with no partitions and replacing one wiki's rows means
rewriting the table. A full refresh is 148 GB of download and is a decision rather than a
schedule:

```
WIKIPEDIA_REBUILD=1 lib/run.sh wikipedia populate --local
```

For what changed between dumps, [`mediawiki_history`](../mediawiki_history/) has every
revision's metadata and [`wikipedia_edits`](../wikipedia_edits/) has the live stream.

## The license asks something of you

Nearly everything else in this collection is public domain or near enough. This is not. The
text is **CC BY-SA 4.0**: attribute it, and if you redistribute a derivative of the text,
share it alike. Some older contributions are additionally under the GFDL. Wikimedia's
[terms of use](https://foundation.wikimedia.org/wiki/Policy:Terms_of_Use) set out what
attribution means in practice — a link to the article, or to a list of authors.

Querying it is not redistribution. Publishing a corpus built from it is.

## Loading it yourself

`WIKI_JOBS` is 3 and should stay there. `dumps.wikimedia.org` rate-limits: six concurrent
connections asking only for `dumpstatus.json` had 297 of 364 requests come back empty, which
is the Foundation telling us what it thinks of that. Even at three, the occasional 429
arrives and the retry absorbs it.

`lbzip2` rather than `bzcat`, for the same reason as `chronicling_america`: one core
decompresses bzip2 at 7.7 MB/s, and 148 GB of it would be a fortnight.

The unit of work is a file, not a wiki — the English `pages-meta-current` is 71 of them — so
a run that stops resumes where it stopped rather than at the start of 43 GB. Files are loaded
smallest first, so a run that is going to fail does so having loaded a hundred whole wikis
rather than a third of the English one.

## See also

- [`wikistat`](../wikistat/) — how often each of these pages was read
- [`mediawiki_history`](../mediawiki_history/) — every revision of every page, as metadata
- [`dbpedia`](../dbpedia/) — a million article abstracts as embeddings
- [`gutenberg`](../gutenberg/) — the other large corpus of freely licensed prose here
