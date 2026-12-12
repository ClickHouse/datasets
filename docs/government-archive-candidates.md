# Large open government and national-archive datasets

A survey, probed on 2026-11-06, **acted on 2026-11-07**: six of the candidates below are now
datasets in the collection — [`courtlistener`](../courtlistener/),
[`chronicling_america`](../chronicling_america/), [`nara`](../nara/),
[`cia_readingroom`](../cia_readingroom/), [`govinfo`](../govinfo/), [`fec`](../fec/) and
[`hansard`](../hansard/). What is left below is the record of why each was or was not taken,
and what was learned probing it. Every size and count below was measured from this machine
anonymously — bucket listings summed with `aws s3 ls --no-sign-request`, file sizes taken from
`Content-Length`, record counts from the sources' own APIs. Nothing here is quoted from a
press release.

What the collection already holds from governments is administrative rather than archival:
[`sec_financials`](../sec_financials/) and [`edgar_logs`](../edgar_logs/),
[`acs_pums`](../acs_pums/) / [`census2012`](../census2012/) / [`lodes`](../lodes/),
[`nypd_complaints`](../nypd_complaints/), [`sfpd_incidents`](../sfpd_incidents/),
[`uk_price_paid`](../uk_price_paid/), [`fcc_amateur`](../fcc_amateur/),
[`us_wind_turbines`](../us_wind_turbines/), [`epstein_files`](../epstein_files/). Tables of
numbers, mostly current. There is no archive of government *documents* in it at all.

**The headline finding is that this is the easy end of the open-data world.** Works of the US
federal government are not copyrightable, so almost everything below is public domain outright
rather than licensed — no attribution clause, no share-alike, no non-commercial trap of the
kind that ruled out GADM and Fannie Mae. The constraint is size and download rate, not terms.

## Tier 1 — large, open, and worth loading

### US case law: CourtListener bulk data

The best size-to-value ratio in this survey by a distance. Every opinion of every US federal
court and most state courts, in full text, as one CSV per table.

| | |
|---|---|
| root | `s3://com-courtlistener-storage/bulk-data/` — public, listable, no credentials |
| snapshot | quarterly; `2026-09-30` is the current one |
| size | **61 GB** bz2 for the whole snapshot |
| the bulk of it | `opinions-2026-09-30.csv.bz2` at **55.3 GB** — the full text |
| the rest | dockets 5.1 GB, opinion clusters 2.5 GB, oral arguments 692 MB, the citation map 533 MB, parentheticals 292 MB, the FJC integrated database 280 MB |
| license | **Public Domain Mark**, stated on their bulk data page; US court opinions are not copyrightable |
| access | plain HTTPS off S3 |

The citation map is the interesting part: it makes the whole of American case law a graph,
which is a query nobody can run on a 61 GB download but everybody could run on this collection.
Four or five tables, loadable in an afternoon.

### US National Archives catalogue

The archival description of the holdings of NARA — what is in the boxes, not the boxes.

| | |
|---|---|
| root | `s3://nara-national-archives-catalog/` — public, listable |
| descriptions | **366,961 objects, 949 GB** of uncompressed JSONL under `descriptions/` |
| authorities | 1,961 objects, 234 MB under `authority-records/` (people, organisations, geography) |
| license | works of the US government; public domain |
| access | anonymous S3 |

949 GB of JSON is a few tens of GB once it is columnar, and it is the only machine-readable
index of a national archive at this scale. The catch is that it is nested JSON of a shape that
changes between record groups, so the work is in deciding which fields become columns.

### Historic American newspapers: Chronicling America

The largest single body of OCR text any government has published.

| | |
|---|---|
| root | `https://chroniclingamerica.loc.gov/data/ocr/` |
| files | **3,064** `.tar.bz2`, one per newspaper title |
| size | mean 907 MB measured over a 13-file sample → **about 2.7 TB** compressed |
| coverage | US newspapers 1756-1963, roughly 20 million pages, page images plus OCR text |
| license | Library of Congress, no known copyright restrictions on the digitised pages |
| access | plain HTTPS |

The same size class as lichess and textusenet, and the same shape of job: a week of
downloading, loadable title by title. The OCR is nineteenth-century newsprint, so it is noisy,
and that is the dataset's character rather than a defect.

### CIA declassified documents

| | |
|---|---|
| root | `https://archive.org/details/ciareadingroom` |
| items | **1,003,512** on archive.org |
| coverage | the CREST 25-year programme archive and the rest of the FOIA reading room |
| license | works of the US government; public domain |
| access | anonymous, but item by item |

A million items fetched one at a time is the problem. The reading room's own bulk zip redirects
rather than serving, so this needs the archive.org item API and the same download discipline
[`textusenet`](../textusenet/) needed. Worth it: it is the single most-cited declassified
document collection there is, and it is a text corpus, which this collection is short of.

## Tier 2 — open and real, but small by this collection's standards

| Source | Measured | License |
|---|---|---|
| **UK Hansard** (`theyworkforyou.com/pwdata/scrapedxml/`) | 20,171 debate-day XML files from 1919; mean 422 KB → **about 8 GB** | Open Parliament License on the underlying Hansard |
| **NASA technical reports** (NTRS API) | **648,559** records | US government, but individual reports can carry third-party copyright |
| **govinfo bulk data** | 15 collections — CFR, FR, BILLS, BILLSTATUS, BILLSUM, PLAW, STATUTE, ECFR, GOVMAN, HMAN, CBD, PPP, SCD, PAI, COMPS; the Federal Register goes back to 2000 | public domain |
| **Federal Register API** | live, 1994 onward, JSON | public domain |
| **EU Open Data Portal** | **1,999,692** catalogue records | CC BY 4.0 on the metadata |

Hansard is the most tempting of these despite the size: 107 years of verbatim parliamentary
speech is a text corpus of real quality, and 8 GB is an afternoon. The Open Parliament License
requires attribution, which is a condition this collection already meets elsewhere.

## Looked at and not pursued

- **USAspending.gov.** The database download page is a JavaScript application and the file
  index under `files.usaspending.gov/database_download/` returns 404 to a plain GET. There is
  a real archive behind it, but it needs the page's own API to find, and the award data is
  also available through cleaner routes.
- **FEC bulk downloads.** `files/bulk-downloads/2024/indiv24.zip` answers 302 rather than
  serving; worth another look with the redirect followed. Individual contributions are
  100 M+ rows and genuinely interesting.
- **UK National Archives Discovery.** The API answers, but `resultsPageSize` caps low and
  there is no bulk export; 32 M catalogue records at a few hundred per request is not a
  reasonable thing to do to somebody's search API.
- **DTIC.** The site is up but the unclassified technical report corpus has no bulk endpoint
  that answered anonymously.
- **EUR-Lex.** The Cellar SPARQL endpoint answers, which is the documented bulk route, but
  the whole corpus through SPARQL paging is the same politeness problem as Discovery.

## What was built, and what the probing got wrong

Seven datasets, in the order they were added:

| Dataset | What the survey said | What it turned out to be |
|---|---|---|
| `courtlistener` | 61 GB, four tables | six tables, 10.9 M opinions, 40 GiB |
| `chronicling_america` | "2.7 TB, a week of downloading" | 2.7 TB but **169 MB/s**, so five hours — and only 2.8% of it is the text, the rest is ALTO XML. Nineteen hours and 1,236 of 3,064 batches in, the Library put a Cloudflare challenge on `/data/`; see the completeness audit |
| `fec` | "302 redirect, worth another look" | the redirect lands in a public GovCloud bucket; 23 GB, seven file kinds, 1980 onward |
| `hansard` | "8 GB, an afternoon" | 20 GB across nine series, and mySociety rate-limits. 40,838 sitting days rather than the 20,171 the probe counted, because the probe only listed `debates/` and `lordspages/`; a day or so of loading, not an afternoon |
| `govinfo` | "15 collections" | BILLSTATUS is the one worth having: 600 MB, five tables, every bill since 2003 |
| `nara` | "949 GB, the harder schema problem" | it was, but the bucket is public so ClickHouse reads it in place and nothing is downloaded |
| `cia_readingroom` | "a million items fetched one at a time is the problem" | the catalogue is ~100 requests via the Archive's bulk search API; only the OCR is a million |

**NASA NTRS was dropped.** 648,559 records and no bulk route: the search API caps `size` at
10 however it is asked, `rows`, `limit`, `perPage` and `pageSize` are all ignored, there is
no OAI-PMH endpoint despite `/oai` answering 200 with the site's own JavaScript, and
`/api/citations/{id}` is a 404. That is 65,000 requests to a public search API for metadata
alone, which is the same objection that rules out UK Discovery and EUR-Lex below, and the
same standard this collection already applies to OEIS and OpenINTEL.

**USAspending stayed out** at the time because the download page is a JavaScript application
and the file index 404'd. **Reversed 2026-11-28:** `files.usaspending.gov/award_data_archive/`
answers an ordinary S3 ListBucket (4,855 objects, 97 GB; the 404 was `database_download/`
without a file name), and the `usaspending` dataset now loads the full-year contract and
assistance files from it - see docs/osint-dataset-candidates.md.

**Two of the seven are still loading, and both loaders had the same flaw.** A download that
the source refuses is a failure for that unit, and both runs treated the next unit as an
independent attempt — so a block that lasted an hour consumed the whole remaining queue as
warnings and the run ended reporting success. `chronicling_america` burned 1,828 batches that
way on 2026-11-07 and made 1,325 refused requests doing it. Both now stop: on the first 429
for the Library of Congress, which does not throttle so much as challenge, and after fifty
consecutive failures for mySociety, which does throttle a request at a time. Both monitors
gained the check that would have caught it — the batch count against the archive's 3,064,
and nine distinct series in `hansard_files` — because every other check in both files is
satisfied by a fraction of the data.
