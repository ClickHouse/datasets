# Historic American newspapers — every page the Library of Congress has OCR'd, to 1963

Every page the Library of Congress has digitised and run through OCR for the National Digital
Newspaper Program: American local news from the colonial press to 1963, one row a page, with
the text.

Around 20 million pages. The 1963 cut-off is copyright, not coverage — the programme digitises
only what is out of it.

- Source: [`chroniclingamerica.loc.gov/data/ocr/`](https://chroniclingamerica.loc.gov/data/ocr/)
  — 3,064 batch tarballs, about 2.7 TB
- Coverage: **1756 to 1963**, every state and territory
- Updates: monthly, though batches arrive only as state partners finish digitising
- License: **no known copyright restrictions**; the Library asserts none over these pages

## Tables

| Table | Description |
|---|---|
| `chronicling_america_pages` | one page: newspaper, date, edition, page number, OCR text |
| `chronicling_america_batches` | the loader's ledger, one row a digitisation batch |

## The text is OCR of newsprint, and it is rough

This is the character of the dataset, not a fault in it. Nineteenth-century newsprint is
small, inked unevenly, printed in narrow columns and often damaged before it was filmed. The
OCR reads columns into each other, turns a long s into an f, and makes an angle bracket out of
a printer's mark at the edge of a column — 62 of the first 41,193 pages loaded begin with a
literal `<` for that reason.

Searching it works and is the point. Parsing it does not. Expect to match loosely:

```sql
SELECT date, lccn FROM chronicling_america_pages
WHERE positionCaseInsensitive(text, 'influenza') > 0 AND date BETWEEN '1918-01-01' AND '1919-12-31'
```

## What is not here

**The ALTO.** Every page is published twice, as `ocr.txt` and as ALTO XML with a bounding box
round every word. The ALTO is 97% of the bytes — 833 MB of the 857 MB in a typical batch — and
word coordinates are no use without the page images, which this archive does not publish at
all. Only the text is loaded. That is also why the download is 2.7 TB and the table is about
100 GB: almost everything fetched is discarded.

**The newspaper titles.** `lccn` identifies the paper and resolves at
`https://www.loc.gov/item/<lccn>/`, but there is no title table here. The only bulk source is
MARC XML under `/data/bib/holdings/`, and the JSON API that used to serve titles now answers a
Cloudflare challenge instead.

## Loading it yourself

Two things decide how long this takes. `lbzip2` instead of `bzcat`, because one core does
7.7 MB/s of bzip2 and that turns 2.7 TB into a four-day job. And politeness: the Library
serves 169 MB/s on a single connection, measured, so `CA_JOBS` is 2 and should stay there.
This is a public institution giving away its own collection.

The load is resumable from `chronicling_america_batches` and can be stopped at any time.

### What is loaded right now

1,236 of the 3,064 batches, 9.5 million pages. On 2026-11-07, 19 hours and 1.1 TB in, the
whole of `/data/` started answering `HTTP 429` with a `cf-mitigated: challenge` header —
Cloudflare bot protection, so there is no `Retry-After` to wait on and retrying does not get
through. The rest of the host now redirects to `www.loc.gov`, but `/data/` is still the bulk
route, so this is a block to sit out rather than a move to follow.

A run that is refused now stops and says so. The first 429 raises a marker in the work
directory, the other worker exits without making a request, and the run ends as a failure
carrying the count it reached. Before that fix it spent five retries on every remaining batch
and finished reporting success, which is how a transient block turns into a dataset that is
quietly missing 60% of the archive.

## See also

- [`textusenet`](../textusenet/) — the other large text archive here, and the other one where
  the corpus is as people actually wrote it rather than as anyone tidied it
- [`gutenberg`](../gutenberg/) — books rather than newspapers, and proofread rather than OCR'd
