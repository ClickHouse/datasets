# Wikimedia Commons — 150 million files, their categories, their uses and their EXIF

The metadata of the largest free media collection there is: every file on Commons with its
size, type, checksum and upload date, the camera that took it where it was a photograph, the
categories it is in, every page on every wiki that uses it, and what Commons' structured data
says it depicts.

None of the pixels. The files themselves are several petabytes and are licensed individually;
this is the catalogue.

- Source: [dumps.wikimedia.org/commonswiki](https://dumps.wikimedia.org/commonswiki/) — the
  monthly MediaWiki SQL dumps and the weekly
  [structured-data](https://dumps.wikimedia.org/commonswiki/entities/) export
- Coverage: **150,426,045 files**, 191 million pages, 1.2 billion category memberships
- Updates: monthly, the 10th at 03:00 UTC, replacing every table
- Licence: structured data and captions are **CC0**, which Commons states explicitly. The file
  metadata is database content under the
  [dumps terms](https://dumps.wikimedia.org/legal.html); the files themselves are not here

## Tables

| Table | Rows | What it is |
|---|---|---|
| `commons_files` | 150 M | **every file**: size, dimensions, MIME, SHA-1, upload time, **and the EXIF** |
| `commons_pages` | 191 M | every page of every namespace — the hub that `page_id` joins to |
| `commons_categories` | ~1.2 B | which categories each page is in |
| `commons_usage` | ~600 M | **which page on which wiki uses each file** |
| `commons_geotags` | 49 M | the files that carry a coordinate |
| `commons_statements` | ~1.6 B | Structured Data on Commons — depicts, licence, creator |
| `commons_captions` | ~11 M | the multilingual one-line captions |
| `commons_dumps` | — | the loader's ledger: which dump each table came from |

`page_id` is the key to everything. `commons_files` carries it, and so do the categories, the
geotags, the captions and the statements; `commons_pages` turns it into a title. The one
exception is `commons_usage`, which is self-contained and joins on the file **name**.

## 24 million photographs with the camera settings

A sixth of the files carry EXIF, and that is the most unusual thing here. `camera_make`,
`camera_model`, `taken`, `f_number`, `exposure_time`, `focal_length`, `iso` and `software` are
broken out into columns; the whole EXIF block is kept as JSON in `exif` for the few hundred
other tags.

The rational tags needed arithmetic rather than parsing: an f-number arrives as the string
`12/5` and a shutter speed as `1/743`, so each is split and divided, and anything malformed
becomes NULL rather than a wrong number. 90% of the files that name a camera also have all
four exposure columns.

**`taken` is the camera's clock**, in no stated timezone, and it is wrong whenever the
photographer never set it. A pile of photographs taken at midnight on 1 January 2000 is a
factory default, not an event.

## What is not in the dumps

**Uploader names.** Wikimedia does not publish the `actor`, `user` or `comment` tables, so
`commons_files.uploader` is an opaque actor id: stable within one dump, countable, groupable,
and not resolvable to a person. The description each uploader wrote is absent for the same
reason. The upload *log* does carry names and is published separately; it is not loaded here.

**The file description pages.** The `{{Information}}` and licence templates that a human reads
on commons.wikimedia.org are wikitext in the page dumps, not in these tables. What is here
instead is the structured-data version of the same facts, which is machine-readable and CC0 but
far less complete.

**Old versions of files.** `commons_files` is MediaWiki's `image` table, which holds the current
version of each file; the `oldimage` table is not dumped.

## The structured data mostly restates the file

Commons runs a Wikibase of its own, and a mediainfo entity's id is `M` plus the page id — so
`commons_statements.page_id` joins straight to the rest, and its `value` holds Wikidata Q-ids
that join to [`wikidata`](../wikidata/).

Of the 1.6 billion statements, most are bot-written and say what the file already says: P1163
MIME type, P3575 data size, P4092 checksum, P2048 and P2049 height and width. The ones that
add something are **P180 depicts** (what is in the picture, as a Wikidata item), **P275** the
licence as an item rather than a template name, **P6216** copyright status, **P170** creator and
**P195** collection.

P180 is both the most interesting and the sparsest: fewer than a tenth of files have ever been
told what they show. Captions are sparser still — 11 million over 150 million files, because
structured data arrived on Commons in 2019 and the backlog is fifteen years deep.

## Titles have underscores, except where they do not

`commons_pages.title`, `commons_files.name`, `commons_categories.category` and
`commons_usage.file` are all in MediaWiki's page-title form: underscores for spaces, no
namespace prefix. They join to each other directly.

`datasets.wikidata_sitelinks.title` uses spaces instead, so crossing between the two needs
`replaceAll(title, '_', ' ')`.

## Two dumps, two dates

The MediaWiki tables come from the monthly `commonswiki` dump and the structured data from the
weekly mediainfo export, so the two halves of this dataset can be a few weeks apart and
`commons_dumps` records both dates. A file uploaded between the two will have columns in
`commons_files` and no statements, or the reverse.

**The dump to use is the newest one in which every table is `done`.** A commonswiki run takes
about a week and the `latest/` directory is per-file, so it will happily offer a finished
`image` from one month beside a finished `page` from another. The loader reads `dumpstatus.json`
and walks backwards until it finds a complete set, which is why it runs on the 10th rather than
the 1st.

## How it is loaded

ClickHouse reads `mysqldump` output natively, straight out of the `.gz`, at about 600 MB/s —
so the five MediaWiki tables are five `SELECT`s over 72 GB of gzip with no decompression step
and no intermediate files. Two of them join: `image` to `page` to get the page id, and
`categorylinks` to `linktarget`, which is where the category name has lived since MediaWiki
1.43 stopped storing it inline.

The structured data is 490 GB of JSON and is chunked the way [`wikidata`](../wikidata/) is:
`lbzip2` streams it, `dd` cuts 8 GB at a time, and each chunk is read twice and deleted.

Downloads come from `dumps.wikimedia.your.org`, one of the mirrors Wikimedia lists, which
serves at 140–250 MB/s against the origin's 5 MB/s — and the origin's `Content-Length` is
checked first, so a mirror that has fallen behind cannot be mistaken for a good one.

## See also

- [`wikidata`](../wikidata/) — the Q-ids that `commons_statements.value` points at
- [`wikipedia`](../wikipedia/) — the articles that `commons_usage` says these files appear in
- [`mediawiki_history`](../mediawiki_history/) — every revision of commonswiki, as events
- [`laion_400m`](../laion_400m/), [`foursquare_places`](../foursquare_places/) — other
  large catalogues of images and places
