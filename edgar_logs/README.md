# SEC EDGAR access logs — who read which company filing, 2003 to 2017

Every request the SEC's EDGAR system served: which company filing was fetched, by whom, and when.
Public corpora of what was *published* are common; this is a public corpus of what was *read*, which
is why it turns up in research on how quickly information reaches investors, who reaches it first,
and what a filing's readership predicts about the stock.

Each row is one HTTP request. The client address is anonymised at source — the final octet is replaced
by three letters, so `101.81.133.jja` can be followed across years but not resolved to a machine.

- Source: https://www.sec.gov/data-research/sec-markets-data/edgar-log-file-data-sets (one zipped CSV per day)
- Coverage: 2003-02-14 to 2017-06-30. The SEC stopped publishing the data sets after 2017 Q2, so this
  dataset is static — it has no update job.
- License: public domain (work of the United States government)

## The log has no names; `edgar_filers` has them

`edgar_logs.cik` is the SEC's Central Index Key and the log carries nothing else — no company
name, no ticker. `edgar_filers` is the SEC's own
[CIK-to-name list](https://www.sec.gov/Archives/edgar/cik-lookup-data.txt), 1,066,570 names
for 992,108 CIKs, and it covers **87.0%** of the 701,256 CIKs that appear in the log. (The
alternative inside this collection, joining to `sec_financials_submissions`, covers 1.8% —
only companies that file structured XBRL statements.)

It is not one row a CIK. Every name a filer has ever used is there, with no date on it and no
flag for which is current, so 5.87% of CIKs match more than one row:

| CIK | names |
|---|---|
| 320193 | APPLE COMPUTER INC, APPLE COMPUTER INC/ FA, APPLE INC, APPLE INC. |
| 1318605 | TESLA MOTORS INC, TESLA, INC. |
| 789019 | MICROSOFT CORP |

So join with an aggregate — `groupUniqArray(name)` to keep them all, `any(name)` if one will
do — and do not expect the one you get from `any` to be the current one. There is nothing in
the file that would let it be.

## Tables

| Table | Rows | Description |
|---|---|---|
| `edgar_logs` | ~100 B | one request: `time`, anonymised `ip`, the `cik` of the filer, the `accession` of the filing and the `extention` (sic) of the document inside it, HTTP `code`, bytes `size`, and the `idx`/`norefer`/`noagent`/`find`/`crawler`/`browser` flags the SEC derived |
| `edgar_logs_days` | one per day | which days of the archive are loaded and how many requests each held — the loader's memory, and the honest answer to how much of the window is here |

## Loading a window of it

The whole archive is about 5,200 days, 1.5 TB zipped and on the order of 100 billion requests — a busy
day in 2017 is 23 million rows on its own — and the SEC serves it one day at a time, so a full load is
a long download rather than a hard one. `EDGAR_FROM` and `EDGAR_TO` bound the window; the default is
the last complete quarter, 2017-04-01 to 2017-06-30, so that a first run finishes in an hour.

```bash
EDGAR_FROM=2003-02-14 EDGAR_TO=2017-06-30 ./edgar_logs/populate/run.sh   # all of it
```

The load is resumable and idempotent at day granularity: before fetching a day it asks
`edgar_logs_days` whether that day is already in, so an interrupted run can simply be started again,
and widening the window later adds only the missing days. Days the SEC never published — a scattering
across the archive — are counted and skipped.

The ledger is what makes that safe. `edgar_logs` itself cannot tell a finished day from one whose
INSERT was killed halfway, because both have rows for it; a day is written to `edgar_logs_days` only
once its INSERT has returned, and a day that is in the data but not in the ledger has its leftover
rows removed — by name, through the parts that attempt created — before it is loaded again.

The SEC asks for a declared User-Agent on automated requests; the loader sends one and it can be
overridden with `EDGAR_UA`.

## Notes on the columns

- `code` is the HTTP status. About 68% of requests are 200, 20% are 301, and 429 (rate limited) is
  common enough to be visible — EDGAR was throttling bulk readers well before it published these logs.
- `find` is the SEC's code for how the request arrived, `idx` marks a filing index page rather than a
  document, and `crawler` is the SEC's own guess. It is unreliable: nearly all of the heaviest readers
  have it set to 0. See [`queries/06_crawlers_versus_people.sql`](queries/06_crawlers_versus_people.sql).
- The `zone` column in the source is `0.0` on every row of every day and is not loaded.
- `cik` and `size` are written as floats in some years and integers in others, so the loader reads the
  CSV as text with an explicit structure and casts. Timestamps are US/Eastern, EDGAR's own zone.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table edgar_logs`.

## Example queries

See [`queries/`](queries/).
