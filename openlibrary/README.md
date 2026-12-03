# Open Library — every edition, work and author in the open catalogue of books

56,900,885 editions of 41,731,960 works by 15,474,645 authors: the whole of
[Open Library](https://openlibrary.org/), the Internet Archive's project to have "one web page for
every book ever published". Each edition has its ISBNs, publisher, date, page count, language,
subjects and cover, and links to its work and its authors; each author links to Wikidata, VIAF,
ISNI and the Library of Congress where those are known. Alongside the catalogue: 13 million
reading-log entries and a million star ratings from its readers, 270,000 reading lists, the size
of 15 million cover images, and the history of merged and deleted records.

The catalogue is assembled from library MARC records (the Library of Congress, among many),
publisher and bookseller feeds, the Internet Archive's own scans, and edits by volunteers. It is
the largest open bibliographic database there is — and, because of how it was assembled, an
uneven one; see below.

## Where it comes from

Open Library publishes its whole database as a [monthly dump](https://openlibrary.org/developers/dumps),
one archive.org item per month (`ol_dump_<YYYY-MM-DD>`). The item holds a file per kind of record
and a combined file that is their union; the per-kind files are read and the combined one is not.

| File | Table |
|---|---|
| `ol_dump_editions_*.txt.gz` (12.6 GB) | `openlibrary_editions` |
| `ol_dump_works_*.txt.gz` (4.1 GB) | `openlibrary_works` |
| `ol_dump_authors_*.txt.gz` (0.8 GB) | `openlibrary_authors` |
| `ol_dump_redirects_*` | `openlibrary_redirects` |
| `ol_dump_deletes_*` | `openlibrary_deletes` |
| `ol_dump_lists_*` | `openlibrary_lists` |
| `ol_dump_other_*` | `openlibrary_other` |
| `ol_dump_ratings_*` | `openlibrary_ratings` |
| `ol_dump_reading-log_*` | `openlibrary_reading_log` |
| `ol_dump_covers_metadata_*` | `openlibrary_covers` |
| `ol_dump_wikidata_*` | `openlibrary_wikidata` |

**Every kind, nothing left out.** The cover images themselves are not here — they are a separate
and much larger archive — but their ids, sizes and dates are, and an image is one URL away:
`https://covers.openlibrary.org/b/id/<id>-L.jpg`. The scanned books' text is not part of Open
Library's catalogue either; `ocaid` names the Internet Archive item that holds a scan.

## License

Open Library's data is dedicated to the public domain under
[CC0](https://creativecommons.org/publicdomain/zero/1.0/). The Wikidata entities are CC0 as well.
The reading log and ratings are anonymous in the dump and stay so here; the lists carry their
owners' public profile names, as on the site.

## Tables

| Table | Rows | Description |
|---|---|---|
| `openlibrary_editions` | 56,900,885 | a published form of a book: ISBN, publisher, date, pages |
| `openlibrary_works` | 41,731,960 | the book as an abstract thing; editions point to it |
| `openlibrary_authors` | 15,474,645 | people and organisations credited with a work |
| `openlibrary_redirects` | 1,831,554 | records merged into another, and where they now point |
| `openlibrary_deletes` | 3,772,730 | records deleted |
| `openlibrary_lists` | 272,921 | readers' lists |
| `openlibrary_other` | 95,080 | subject pages, series, languages, libraries, site pages and the rest |
| `openlibrary_ratings` | 1,069,316 | one to five stars, per book and day |
| `openlibrary_reading_log` | 13,221,086 | Want to Read / Currently Reading / Already Read / Stopped Reading |
| `openlibrary_covers` | 14,948,491 | cover image ids, pixel sizes and dates |
| `openlibrary_wikidata` | 169,128 | the Wikidata entities authors are linked to, as Open Library fetched them |
| `openlibrary_snapshots` | one per file per load | which dump each table came from |

(As of the 2026-10-31 dump.) 24.2 GiB compressed, 17.2 GiB of it editions — most of that `doc`.

## Two layers: columns and `doc`

The editions, works, authors, lists and `other` tables carry typed columns for the fields people
query, named as Open Library names them, and `doc`: the record exactly as the dump has it, as a
JSON string. An edition record has more than sixty possible fields — table of contents, weight,
dimensions, contributor roles, other classifications, links — and only the common ones are
columns. `JSONExtractString(doc, 'weight')`, or `doc::JSON` on a few rows.

Two renamings: the record's `last_modified` is `modified`, and `created` is lifted out of its
`{"type": "/type/datetime", "value": ...}` wrapper. Fields Open Library stores either as a string
or as `{"type": "/type/text", "value": ...}` — `description`, `notes`, `bio`, `first_sentence` —
are flattened to the text. Author and work references, stored as `[{"key": "/authors/OL..A"}]`,
are arrays of keys, and `languages` is MARC codes (`eng`) rather than `/languages/eng`.

## Things to know before you count

- **Edition, work, author.** An edition is a thing with an ISBN; a work is what it is an edition
  of; most questions about "books" are about works. `works[1]` is an edition's work (an edition
  almost never has more than one), and `openlibrary_works.authors` its authors. Editions carry
  `authors` too, but less consistently.
- **It is assembled, not catalogued.** Bulk imports over eighteen years — library MARC,
  Amazon, Better World Books, publisher ONIX — plus volunteer edits. So the same work can exist
  twice until someone merges it (the merge then appears in `openlibrary_redirects`), an edition can
  sit without a work, and free-text fields are whatever the source said. `source_records` says where
  each edition came from.
- **`publish_date` is text.** '1997', 'February 27, 1997', '[c1985]', 'Jan 01, 2010'.
  `publish_year` is the first plausible year in it (1000–2099), NULL when there is none. The same
  goes for `first_publish_date` on works and the birth and death dates of authors, which are left as
  text.
- **A key in another table may be gone.** Merges and deletions continue while the dump is being
  written, and old links never die: a key that is in no main table is usually in
  `openlibrary_redirects` (follow `location`, possibly more than once) or `openlibrary_deletes`.
- **ISBNs are as entered.** Mostly digits only; a few carry hyphens or an X check digit in lower
  case. Normalise before joining to another catalogue.
- **The Wikidata entities are in the REST API's shape**, not the classic dump's: `statements`
  rather than `claims`, `value.content` rather than `mainsnak.datavalue.value`. A date of birth is
  `JSONExtractString(doc, 'statements', 'P569', 1, 'value', 'content', 'time')`.
- **Readers' activity is a small, self-selected sample.** The reading log and ratings come from
  Open Library's users since 2017–2018, and the Want to Read shelf dominates (10.9 of 13.2 million
  entries). They show what this community wants to read, not what the world reads.

## How it is kept up to date

Open Library writes the dump at the end of each month. The update asks every morning which dump
is newest — one `HEAD`, by where `ol_dump_latest.txt.gz` redirects — and stops unless some kind of
it is not yet in `openlibrary_snapshots`. Otherwise it downloads each kind from the item's US
nodes with eight connections, loads it into a staging table, checks the insert's row count against
the staging table and against 90% of the table it would replace, and swaps; a ledger row follows
each swap, so a run that fails part-way resumes at the next kind. A whole dump takes a few hours,
most of it the editions.

## Example queries

`queries/` has: looking up an ISBN and walking from the edition to its work and authors, the
books readers most want to read with their ratings, editions per year and how the ISBN spread, the
works with the most editions, and authors joined to their Wikidata entities.
