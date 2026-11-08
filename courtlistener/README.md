# American case law — every opinion CourtListener holds, Supreme Court to state trial courts

Every opinion [CourtListener](https://www.courtlistener.com/) holds — 10,174,551 cases and the
documents that decided them, from the Supreme Court of the United States down to state trial
courts, 1658 to last quarter — in full text, with the citation graph that joins them together.

Opinions of United States courts are not copyrightable. The Free Law Project marks the bulk
files with the **Public Domain Mark** accordingly: no attribution clause, no conditions.

- Source: `s3://com-courtlistener-storage/bulk-data/` — a public, listable bucket; 61 GB of
  bz2 per quarterly snapshot
- Coverage: **July 1658 to the current quarter**
- Updates: quarterly, on the 12th of January, April, July and October
- License: **Public Domain Mark**

## Tables

| Table | Rows | Description |
|---|---|---|
| `courtlistener_citation_map` | 78,404,647 | which opinion cites which — the graph |
| `courtlistener_dockets` | 72,998,758 | the court's own file: docket number, court, dates, cause |
| `courtlistener_citations` | 18,130,235 | the reporter citations a case is printed at |
| `courtlistener_opinions` | 10,903,928 | one opinion document: its text, its author, its type |
| `courtlistener_clusters` | 10,174,551 | one decided case: parties, date, judges, how often it is cited |
| `courtlistener_courts` | 3,361 | every court covered, federal to tribal to defunct |

45 GiB on disk in total, of which the opinion text is 34 GiB.

## An opinion is not a case

A case decided with a dissent and two concurrences is **four rows** in
`courtlistener_opinions` and **one** in `courtlistener_clusters`. CourtListener calls the
case a cluster for that reason, and `opinions.cluster_id` is what joins them. Count cases
with the clusters table and opinions with the opinions table; counting rows in the wrong one
is the easiest mistake to make here.

The dates live on the cluster, not the opinion: `opinions.date_created` is when CourtListener
ingested the document, and `clusters.date_filed` is when the court decided the case.

## The text is usually markup

CourtListener gets documents from court websites, from the Harvard Caselaw Access Project,
from Lawbox, from Columbia, and from its own OCR, and each arrives in a different form. The
bulk file carries seven columns for the same opinion and fills whichever applies. They are
coalesced into one `text` column here, in order of how close each is to the words the court
published, and `text_format` records which one won.

In practice most of it is XML or HTML rather than prose, so:

```sql
SELECT extractTextFromHTML(text) FROM courtlistener_opinions WHERE id = 108713
```

An eighth upstream column, `html_with_citations`, is CourtListener's own re-rendering with
hyperlinks inserted. It is not loaded: it duplicates whichever of the seven is set and would
double the size of the table for nothing.

**There is no text index**, so a search over the whole corpus reads the column: 34 GiB of
ZSTD(9) is about three minutes to decompress, and `hasToken` is no faster than
`positionCaseInsensitive` because the cost is the decompression rather than the matching.
`06_searching_ten_million_opinions.sql` scopes itself to one court for that reason and says
so. A `tokenbf_v1` skip index would be the obvious improvement and is not here yet.

## The CSV is not CSV

The bulk files are written by PostgreSQL `COPY TO ... WITH (FORMAT csv, ESCAPE '\')`. That
escape is the trap: standard CSV doubles an embedded quote and Postgres here backslashes it,
so any ordinary CSV reader — ClickHouse's `CSV` format included — treats the `\"` inside an
opinion as the end of the field and puts the whole rest of the row in the wrong columns.
There is no setting for it.

[`pgcsv2tsv.c`](pgcsv2tsv.c) reads the PostgreSQL dialect and writes TSV. It was checked
field for field against Python's `csv` module with the same dialect — 343,046 fields of the
opinions table and 67,220 of the courts table, no disagreement. If you are loading these
files yourself somewhere else, this is the part to get right.

The other practical note: bzip2 decompresses at 7.7 MB/s on one core here, which is two hours
for the opinions file alone. `lbzip2` does the same bytes in six minutes across 32 cores and
was verified byte-identical on the complete files.

## Most of what the Supreme Court files is not a decision

Counting rows where `court_id = 'scotus'` gives 115,243 for the 1990s. The Court decides
fewer than a hundred cases a year. The difference is the orders list: a cluster is created
for every denial of certiorari, and those rows have a case name, a date and a U.S. Reports
citation, so nothing about them says "this is not a decision". What does is that nobody ever
cites one — `citation_count > 0` separates them, and recovers the real merits docket, which
peaked in the early 1980s and has fallen by three quarters since. The same contamination
affects any average taken over the table: the median SCOTUS opinion in the 1980s is 34
characters long, because most of them are one-line orders.

## Seven bad dates in ten million

`clusters.date_filed` has two rows dated in the future — a 1909 case typed as 2109 and a 2018
one as 2028 — and five with no usable date at all, which land on the zero date. They are
upstream typos and are left exactly as they arrive rather than quietly corrected. It is a
seven-in-ten-million problem and only matters if you take `max(date_filed)` as the end of the
record; `WHERE date_filed BETWEEN '1600-01-01' AND today()` is the honest bound, and gives
1658-07-01 to last quarter.

## Every snapshot restates everything

CourtListener publishes a full dump each quarter, and an opinion scanned last week can be a
1911 case, so every table is replaced whole on each run and there is no ledger. That is also
why the update script is the populate script.

## See also

- [`sec_financials`](../sec_financials/) — the other large body of United States primary
  documents in the collection
- [`epstein_files`](../epstein_files/) — a congressional release, and the other place here
  where the interesting column is a wall of text
