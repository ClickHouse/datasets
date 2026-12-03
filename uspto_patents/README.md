# uspto_patents — every US patent since 1976 and every published application since 2001

License: **PatentsView tables CC BY 4.0** — "All content is licensed under a Creative Commons
Attribution 4.0 License ... Attribution should be given to PatentsView (www.patentsview.org) for
use, distribution, or derivative works" (patentsview.org, data download tables page). The
**Patent Assignment Dataset** is a work of the US Government (USPTO Office of the Chief
Economist) and in the public domain. The underlying patent documents are public records.

PatentsView's research database, built by the USPTO's Office of the Chief Economist from the
USPTO's own full-text files: one table per PatentsView table — the patents, their applications,
inventors and assignees after PatentsView's **disambiguation** (one id per real person or
organisation across all their patents), locations geocoded, CPC/IPC/USPC/WIPO classifications,
the citation graph, government-interest statements, and the full text of claims, summaries,
detailed descriptions and drawing descriptions. Plus the USPTO's Patent Assignment Dataset: every
recorded transfer of patent ownership since 1970.

- Source: the USPTO [Open Data Portal](https://data.uspto.gov/bulkdata/datasets), Bulk Datasets
  API, products `PVGPATDIS` (granted, ~35 tables), `PVPGPUBDIS` (pre-grant, ~25 tables),
  `PVGPATTXT` and `PVPGPUBTXT` (long text, one file per year), `ECORSEXC` (assignments)
- Size: ~235 GB of zips, ~1 TB of TSV; on the order of two billion rows across 74 tables
- Coverage: grants from 1976-01-06, publications from 2001-03-15, to the latest PatentsView
  release (quarterly, about a quarter behind)
- Updates: weekly check; a release re-issues every file and rebuilds every table

## An API key is required

PatentsView moved its downloads to the Open Data Portal in 2025. The old direct links
(`https://s3.amazonaws.com/data.patentsview.org/download/g_patent.tsv.zip` and the rest) now
answer **403 AccessDenied**, and the portal's Bulk Datasets API answers **401 Unauthorized** to
every request without an `X-API-KEY` header — the product listing
(`/api/v1/datasets/products/<product>`) and the file download
(`/api/v1/datasets/products/files/<product>/<file>`) alike. Verified 2026-11-28.

The key is free: a USPTO.gov account verified through ID.me, then **MyODP** at
https://data.uspto.gov/myodp. Put it in `config.env` as `USPTO_API_KEY`. Without it the loader
stops at the first request with a message saying so.

## Tables

All tables are `uspto_patents_<PatentsView table name>`. Granted-patent tables start `g_` and key
on `patent_id`; pre-grant tables start `pg_` and key on `pgpub_id`.

| Table | Rows (approx.) | What |
|---|---|---|
| `uspto_patents_g_patent` | 9.4 M | one row per granted patent: type, date, title, kind, claims count |
| `uspto_patents_g_application` | 8.9 M | the application each patent issued from, with filing date |
| `uspto_patents_g_patent_abstract` | 9 M | abstracts |
| `uspto_patents_g_inventor_disambiguated` | 25 M | inventors, one `inventor_id` per person |
| `uspto_patents_g_assignee_disambiguated` | 8 M | owners at grant, one `assignee_id` per organisation |
| `uspto_patents_g_location_disambiguated` | 100 k | geocoded locations of inventors and assignees |
| `uspto_patents_g_cpc_current`, `_cpc_at_issue`, `_ipc_at_issue`, `_uspc_at_issue`, `_wipo_technology` | 10–60 M each | classifications |
| `uspto_patents_g_us_patent_citation` | 140 M | the citation graph between US patents |
| `uspto_patents_g_us_application_citation`, `_foreign_citation`, `_other_reference` | tens of M each | citations to publications, foreign patents and non-patent literature |
| `uspto_patents_g_claims` | ~150 M | every claim of every patent, full text (`file_year` = grant year) |
| `uspto_patents_g_brf_sum_text`, `_detail_desc_text`, `_draw_desc_text` | 9 M / 9 M / ~100 M | the specification, full text |
| `uspto_patents_g_persistent_assignee`, `_persistent_inventor` | hundreds of M | the disambiguated id of each assignee/inventor in every past release, unpivoted |
| `uspto_patents_pg_published_application` | 8 M | one row per pre-grant publication |
| `uspto_patents_pg_granted_pgpubs_crosswalk` | 10 M | application ↔ publication ↔ patent |
| `uspto_patents_pg_*` | | the pre-grant counterparts of the tables above |
| `uspto_patents_assignment` | ~10 M | one row per recorded assignment document |
| `uspto_patents_assignment_assignee`, `_assignor`, `_documentid`, `_documentid_admin`, `_conveyance` | | its parties, the patents it covers, and its classification |
| `uspto_patents_files` | | load ledger: one row per source file per build, with independent counts |
| `uspto_patents_builds` | | one row per table swap |

Each table's `.sql` carries the column comments; PatentsView's
[data dictionary](https://patentsview.org/download/data-download-dictionary) has the rest.

## Things to know before querying

**`patent_id` is text.** Utility patents are numbers (`10000000`); designs are `D…`, plants `PP…`,
reissues `RE…`, statutory invention registrations `H…`, defensive publications `T…`. A numeric
comparison needs `match(patent_id, '^[0-9]+$')` first. `pgpub_id` is eleven digits, year first.

**Disambiguated ids are not stable across releases.** `inventor_id` and `assignee_id` are
recomputed every quarter; the `*_persistent_*` tables map each document's inventor/assignee to the
id it had in every release since 2017. They are stored long — one row per (document, sequence,
release) with an id — rather than as the source's one column per release, which grows every
quarter.

**`*_current` versus `*_at_issue`.** CPC is re-assigned retroactively; `g_cpc_current` is today's
classification of every patent back to 1976, `g_cpc_at_issue` what was printed (CPC only exists
from 2013). Use current for trend analysis.

**Impossible dates are NULL.** The source carries dates as typed into USPTO records, including
`1074-08-14` and `2013-00-00`. Date32 holds 1900–2299; a value outside that, or not a real date,
is NULL rather than saturated to 1900-01-01. 48 of 8.9 M filing dates in `g_application`.

**Flags.** `withdrawn`, `rule_47_flag`, `deceased_flag`, `exemplary` and the crosswalk's
`current_*_flag` are `Nullable(Bool)`; the source writes some as `0/1` and others as `TRUE/FALSE`,
sometimes both in one column.

**Long-text tables carry `file_year`** — the grant year (`g_`) or publication year (`pg_`) of the
yearly file the row came from.

**The assignment tables join on `rf_id`** (reel × 10000 + frame of the recorded document), and to
patents through `uspto_patents_assignment_documentid.grant_doc_num`. `_conveyance.convey_ty` and
`employer_assign` are the Chief Economist's classification: most recorded assignments are
inventors assigning to their employer, not sales.

## Loading

```
uspto_patents/populate/run.sh                               # everything, days
USPTO_ONLY='^uspto_patents_g_patent$' uspto_patents/populate/run.sh   # one table
USPTO_JOBS=2 uspto_patents/populate/run.sh                  # two tables at a time (default 1)
```

**The unit is a table, rebuilt whole and swapped in.** PatentsView rebuilds its database every
quarter — the disambiguation is redone from scratch, so ids and even row counts move — and the
portal re-issues every file. A table is rebuilt when the names, sizes or modified times of its
files differ from those of its last swap (`uspto_patents_builds.release`), in a staging table, and
moved in with `replace_from_staging`.

A table of yearly files is built a year at a time: each file into `<table>_f`, checked, then moved
into `<table>_rel`; when every year is in, `_rel` replaces the table. An interrupted build resumes
at the year it was on, reconciling `_rel` against the ledger first (a year moved in but not yet
recorded is recorded from the staged count; anything else that disagrees restarts the table).

**Every file is counted twice, independently.** The files are quoted TSV — every string in double
quotes, doubled quotes inside, real newlines inside claims and descriptions — so `wc -l` is no
count. The loader counts records by quote parity (`tr` and Python, no ClickHouse) and refuses a
file unless that count, the rows `query_log` says the insert wrote, and the staging table's count
all agree. The ledger keeps both numbers; the monitor rechecks them.

**Read by position, header checked.** Each file is read as `CustomSeparatedWithNames` with a tab
delimiter, CSV escaping and `input_format_with_names_use_header = 0`, every column a String and
converted explicitly. The header is compared to the column list of the table's own `.sql` first,
so a renamed or inserted column stops the load instead of shifting data. Numbers that do not parse
and integers that do not fit fail the file with the column's name (a `throwIf` in the `WHERE`).

**Streamed out of the zip, read once.** Nothing is unpacked to disk: `unzip -p` feeds
clickhouse-local's stdin table (`--input-format` and `--structure`, `FROM table`). The obvious
alternative, `file('/dev/stdin', ...)` alongside `--input-format`, gives stdin two readers that
take blocks from the same pipe — it lost 25,077 of g_claims_1976's 666,013 rows without an
error, which is how the independent count earned its place.

**A refusing portal stops the run.** 401, 403 or 429 raises `.state/uspto_patents/blocked` and
stops every worker; a product listing with fewer files than it has ever had (35/25/190/90/1) or a
declared file count that disagrees with the listing is treated as a failed listing, not a smaller
source. A file the listing has but this directory has no `.sql` for — a table PatentsView added —
is reported and skipped.

Memory: long-text inserts use blocks of 20,000 rows; one table at a time by default, because the
writer is shared.

## What is not here

- **PVSORTED** (beta re-ordering of inventor/applicant/assignee sequences) and **PVANNUAL**
  (small annual summary CSVs): derived from the same data; the beta has no stable schema yet.
- The USPTO's own full-text XML (`PTGRXML`, `APPXML`), image products and the daily assignment XML
  (`PASDL`, `PASYR`): the same documents PatentsView parses; the tables here are the structured form.
- Patent examination data (PatEx, `ECOPAIR`), office actions, litigation, maintenance fees: other
  research datasets on the same portal, not loaded.

## Tested

Against copies of the same PatentsView files from the Internet Archive (the portal needs the key):
every one of the 74 tables' header check and SELECT run on a real sample of its file and inserted
into a table built from its `.sql`, with output column names identical to the table's and the
independent record count equal to the rows inserted; and whole files streamed out of their zips
end to end, independent count equal to rows inserted in each: `g_patent` of the 2025-09-30 release
(9,361,444), `g_application` (8,887,790), `g_claims_1976` (666,013), `g_detail_desc_text_1976`
(68,887) and `pg_draw_desc_text_2001` (620,726). The monitor's SQL was run against those tables.

## See also

- [`sec_financials`](../sec_financials/) — the companies that own many of these patents
- [`openalex`](../openalex/) — the scientific literature patents cite in `g_other_reference`
