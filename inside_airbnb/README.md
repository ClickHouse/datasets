# inside_airbnb — every Airbnb listing, night and review Inside Airbnb has collected

Inside Airbnb collects Airbnb's public listings for about 120 cities, regions and countries,
quarterly (some monthly), and publishes each snapshot as three files: the listings, the next 365
nights of every listing's calendar, and every review. This is every one of those snapshots that can
still be downloaded — not only the year the website links to, but the older ones still on the
server, found through copies of the website kept by the Internet Archive since 2015.

- Source: [Inside Airbnb](http://insideairbnb.com), a project of the Housing Justice Data Lab
- License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); terms, attribution and the
  list of changes made here in [`LICENSE-inside_airbnb.txt`](LICENSE-inside_airbnb.txt)
- Updates: daily at 06:40 UTC; new snapshots are appended, old ones are never removed

**Attribution.** Inside Airbnb asks that any use name it as the data provider, give the area and
snapshot date(s) used, and link to http://insideairbnb.com. Its data policy also asks, as a
request alongside the license, that the data not be republished; see the license file.

## Tables

| Table | Rows | Description |
|---|---|---|
| `inside_airbnb_listings` | ~25 M (est.) | one per listing per snapshot: 33 typed columns plus the whole source row as JSON |
| `inside_airbnb_calendar` | ~7-8 B (est.) | one per listing per night per snapshot: availability, and the price until mid-2025 |
| `inside_airbnb_reviews` | tens of millions (est.) | one per review (per listing it is attached to), from the newest snapshot that had it |
| `inside_airbnb_snapshots` | 6716 | every snapshot known, from the live site or an archived copy of it |
| `inside_airbnb_files` | — | the load ledger: one row per file, with its header and row count |

Sizes measured on the 614 snapshots the live site listed on 2026-11-27: 3.96 GB of listings,
6.37 GB of calendars and 36.2 GB of reviews, compressed. Eighteen sample files from 2017 to 2026
loaded with row counts identical to Python's `csv` module's count of the same files.

## What a snapshot is

Each row carries the `area` it came from — the path on data.insideairbnb.com, such as
`united-states/ny/albany` or just `ireland` — and its `snapshot_date`, both taken from the URL,
never from the file. `country`, `region` and `city` are the path's components. One area contains
another: `ireland` covers the whole country and `ireland/leinster/dublin` is also published, so
never add the two together.

A snapshot is a census of the listings live on that day, and a calendar is what each of them said
about the next year on that day. So the same listing appears in every snapshot it survived, and
the same night appears in every snapshot that could see it — compare them to watch a price being
changed or a night being booked:

```sql
SELECT snapshot_date, date, available, price
FROM datasets.inside_airbnb_calendar
WHERE area = 'switzerland/vd/vaud' AND listing_id = 14793111
ORDER BY date, snapshot_date
```

## Prices

**Prices are in local currency**, although the files always write them with a `$` — euros in
Amsterdam, francs in Vaud.

**Nightly calendar prices stop in mid-2025.** Vaud, collected monthly, has a price on every night up
to 2025-05-02 and none from 2025-07-04 (its 2025-06-06 calendar is a header with no rows). There
is an earlier two-month hole, November and December 2023, and the 2017 snapshots price only the
nights still available. After mid-2025 the price is NULL; the listing-level `price` in
`inside_airbnb_listings` is still collected, though empty for a growing share of listings
(Amsterdam 2026-09-16: 43%).

| Vaud calendar | nights | with a price |
|---|---|---|
| 2017-03-23 | 667,950 | 361,347 (the available ones) |
| 2023-10-01 | 1,899,466 | 1,899,466 |
| 2023-11-01 | 1,894,719 | 365 |
| 2025-05-02 | 2,056,045 | 2,056,045 |
| 2025-07-04 | 2,085,610 | 0 |

`available = false` means booked **or** blocked by the host; the source does not distinguish them,
which is why even the far end of a calendar is mostly unavailable in cities with night caps.

## Listings: the columns change, the row is kept

Inside Airbnb's columns have changed many times — 95 in 2017, 106 in 2020, 75 in 2023, 96 in 2026 —
so the table promotes the 33 that have lasted into typed columns and keeps the whole row in
`record`, a JSON object keyed by the file's own header. A column a year did not have is NULL, not a
default; anything else is one call away:

```sql
SELECT snapshot_date, price, JSONExtractString(record, 'estimated_revenue_l365d') AS revenue
FROM datasets.inside_airbnb_listings
WHERE area = 'the-netherlands/north-holland/amsterdam' AND id = 28871
ORDER BY snapshot_date
```

`estimated_revenue_l365d` (Inside Airbnb's own estimate of the last year's takings) is 24735 in
the 2026-09-16 snapshot and empty in 2023-12-12, whose collector did not produce it.

`review_scores_rating` was out of 100 until 2021 and out of 5 since.

## Reviews

A snapshot's reviews file is cumulative — every review the listing has had — so each review is
offered again by every later snapshot. The table is a ReplacingMergeTree on `(listing_id, id)`
keeping the newest copy; count with `FINAL`. The key is the pair because Airbnb attaches one review
to every listing of a multi-listing host: Amsterdam's 2026-09-16 file has 6,552 review ids on more
than one listing, up to twelve each. A review Airbnb later deleted stays here from the last
snapshot that had it.

## How the snapshots are found

The site's get-the-data page lists each area's current snapshot and, behind a "show archived data"
toggle, about a year of earlier ones — 614 snapshots of 124 areas on 2026-11-27. Older snapshots are
unlinked but still on the server (Amsterdam's 2023-12-12 downloads; it left the page in 2024), and
the bucket refuses to list itself. Until 2022 the page listed every archived snapshot inline, and the
Internet Archive has kept copies of it most months, so
[`wayback_snapshots.tsv`](wayback_snapshots.tsv) is every snapshot those copies link to: 6,321 snapshots of 126 areas, 2015-2026, including six areas the site no longer lists at all (Beijing, Shanghai, Manchester, Gauteng, all of Australia, and an early `new-york-city` path).
[`harvest-wayback.sh`](harvest-wayback.sh) regenerates it; it is committed so a load never depends
on web.archive.org.

Most of the old ones have been deleted, not merely unlinked. Of 80 Wayback-only calendars sampled
on 2026-11-27, 25 were still on the server: none of the sampled 2015-2017 and 2019 snapshots, about
a third of 2020-2023, nearly all of 2024-2025. (Vaud is the exception — the site still lists its
monthly snapshots back to 2017.) S3 answers 403 for a key that does not exist, and the ledger
records that as `missing` and never asks again.

From that sample, roughly 1,900 old snapshots are recoverable on top of the 614 listed, which puts
the calendar at very roughly 7-8 billion nights; the monitor's floors are set well below that until
the first full load measures it. Reviews are the bulk of the download, ~36 GB for the listed
snapshots alone, because every snapshot repeats them all. A snapshot the live site
lists must download — ten consecutive failures stop the run rather than write off what is left.
Snapshots older than Inside Airbnb's own page ever showed, and any never captured by the Archive,
are not here; Inside Airbnb handles requests for those itself.

## Loading

```
lib/run.sh inside_airbnb populate      # everything; resumable, IAB_JOBS=3 files at a time
IAB_AREA='portugal/%' IAB_FROM=2026-01-01 lib/run.sh inside_airbnb populate   # a smoke test
```

Each file is one unit. Its INSERT is named from the area, date and file, and whatever an earlier
attempt at it committed is dropped by that name first; the ledger row is written only after the
inserted row count (from `query_log`) equals the file's own count. A file whose key columns do not
parse, or whose header lacks one, stops the whole run instead of loading defaults.
