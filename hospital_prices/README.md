# hospital_prices — what US hospitals say they charge, and what each insurer pays them

Every standard charge in the price transparency files of US hospitals: the list price, the cash
price, and the rate negotiated with each insurer and plan, for every item and service a hospital
provides — an MRI, a hip replacement, a night in intensive care, a box of gauze. One row per item,
setting, payer and plan, from about five thousand files covering most of the hospitals in the
country, and every later version of each file as hospitals republish them.

Since 2021 federal rules have required every licensed hospital in the United States to publish
its standard charges in a single machine-readable file ([45 CFR 180.50](https://www.ecfr.gov/current/title-45/subtitle-A/subchapter-E/part-180)).
Since July 2024 that file has had to follow a CMS template, and since 2026 version 3.0 of it, which
adds the allowed-amount statistics — median, 10th and 90th percentile, claim count — for rates that
are not a fixed dollar amount. Negotiated rates between hospitals and insurers were trade secrets
until then; this is the first time they have been public, and these files are where they are.

## Where it comes from

There is no central copy. Each hospital publishes its file on its own website (or a vendor's),
and since 2024 has had to keep a plain text file called `cms-hpt.txt` at the root of that website
naming each of its locations and the URL of the file that covers it. CMS used to list the files in
its Provider Data Catalog and has withdrawn that list. So every run is a crawl:

1. **Which websites to ask.** The union of two public lists of hospital websites —
   [TPAFS/transparency-data](https://github.com/TPAFS/transparency-data) (`machine_readable_links.csv`,
   about 7,200 hospital file links from 2023, Apache-2.0) and
   [cms-hpt-tracker](https://github.com/anthonyisnotadev/cms-hpt-tracker) (`domains.json`, a website
   for each of 1,639 CMS-listed hospital domains, 2026, AGPL-3.0) — plus every hospital website and
   file page this dataset has seen in an earlier run. Only the domain names are taken from those
   lists, as places to look; nothing of theirs is republished. About 7,000 websites, counting the
   bare and `www.` forms of each.
2. **Ask each for `/cms-hpt.txt`.** On 2026-11-27, 4,540 of about 7,300 answered with one -
   2,241 distinct ones once example.org and www.example.org serving the same file are counted
   once - listing 5,992 locations and 5,017 distinct files on 1,273 hosts. Recorded in `hospital_prices_domains` and
   `hospital_prices_locations`.
3. **Fetch every file it lists, and load what is new.** A conditional GET where the server
   supports it, so an unchanged file costs a 304. A file is identified by the SHA-256 of what was
   downloaded, so the same content at two URLs, or fetched again next month, is loaded once.

The files themselves are large and uneven: 3,050 of them stated their size on 2026-11-27, totalling
875 GB, with a median of 58 MB and the largest 37 GB. Half are CSV, a fifth JSON, a tenth zipped,
and the rest served by scripts with no extension; one in twenty-five is an Excel workbook.

### Coverage, and what is not here

The rule applies to about 6,000 hospitals. This dataset has the ones whose website is on one of the
lists above and serves a `cms-hpt.txt` to an automated client, which is most but not all of them:

- **Hospitals not on either list**, or whose `cms-hpt.txt` is missing (404) or is an HTML page.
  `hospital_prices_domains` records every website asked and what it answered.
- **Files we could not download** — dead links in the hospital's own `cms-hpt.txt` (about one in
  ten), bot walls that refuse data-centre addresses (403), and servers too slow to finish.
  `hospital_prices_fetches` records every attempt; query 05 summarises it.
- **Files not in a CMS layout**: a pre-2024 format of the hospital's own, a workbook of contract
  tables, a PDF behind a `.csv` name. They are in `hospital_prices_files` with format
  `unsupported` and the reason in `error`, and have no rows. (2 of 51 in a random sample.)

Not included at all, on purpose:

- **Insurers' price transparency files** ([Transparency in Coverage](https://www.cms.gov/healthplan-price-transparency)).
  The same negotiated rates seen from the payer's side, every provider in every network — and
  about a petabyte of JSON a month across all insurers, a single insurer's in-network files running
  to terabytes. That is beyond what this collection can hold, and loading a chosen subset of it
  would be the partial dataset this collection avoids.
- **Third-party aggregations.** Trilliant Health's free directory of hospital files and its
  consolidated DuckDB database cover similar ground; their terms of service forbid automated collection and
  redistribution, so nothing here comes from them. Everything is fetched from the hospitals.

## License

The files are published by the hospitals because federal regulation requires it, and requires
them to be accessible "free of charge", without a user account, without giving personal
information, and "to automated searches and direct file downloads" (45 CFR 180.50(d)(3)). They
carry no license of their own, and what they contain is prices — facts. This dataset republishes
them as such.

Contact names and email addresses in `hospital_prices_locations` (and `attester_name` in the
files) are the point of contact and attesting officer the rule requires each hospital to publish,
and are kept as published.

## Tables

| Table | Description |
|---|---|
| `hospital_prices_charges` | one row per item, setting, payer and plan, in every version of every file |
| `hospital_prices_files` | one row per distinct file content: its header (hospital, license, attestation, template version), format, size, row count, or why it could not be read |
| `hospital_prices_fetches` | every download attempt, per run: status, validators, content hash |
| `hospital_prices_locations` | every entry of every `cms-hpt.txt`, per run |
| `hospital_prices_domains` | every website asked for a `cms-hpt.txt`, per run, and the file as served |

## Three layouts, one table

The CMS template comes in three layouts, and hospitals use all of them: a "tall" CSV with a line
per item and payer, a "wide" CSV with a line per item and four to eight columns per payer and plan
(a hospital with a hundred contracts writes several hundred columns), and JSON. All three are the
tall layout here. A wide line becomes one row per payer and plan with any value; a JSON
`payers_information` entry is one row; an item that no payer has negotiated still has one row,
with `payer_name` empty, so its gross and cash prices are kept. Excel workbooks in the template's
CSV layout are read too.

The files follow the template loosely: headers with stray spaces and typos, columns of the
hospital's own (Epic's `*_internal` columns are in a good share of files), columns in any order,
v2 and v3 keys side by side in one document. Columns are matched by name, not position, and
nothing is dropped: a column or key that is not part of the template goes into `extra` under its
original name, and so does the text of any number that would not parse.

## Things to know before you compare

- **Keep only the current file of each hospital.** Every version we have fetched is in the table,
  so a hospital that republished is in it twice. The example queries all start with the same
  `current` CTE: the newest content of every URL fetched in the latest run.
- **Filter on `code_type` and `code`.** A chargemaster line carries several codes — the hospital's
  internal CDM number, the revenue code, and the CPT or DRG people actually search for — and `code`
  is the most specific of them (CPT and HCPCS first, then DRGs, the CDM number last). All of them
  are in the `codes` map: `codes['RC']`, `codes['NDC']`.
- **Values are as the hospital wrote them.** `negotiated_percentage` is 60 in one file and 0.6 in
  another for the same 60% of charges. `count` is text, because the template allows
  `1 through 10`. Some hospitals write 999999999 in a dollar column to mean "see the algorithm".
  `methodology` is lower-cased and otherwise free text, though nearly all of it is one of the five
  template values.
- **Algorithms are text.** A rate that is "120% of the Medicare rate" or "the lesser of $24,000
  and 80% of billed charges" has no dollar figure: `negotiated_dollar` is NULL and the formula is
  in `negotiated_algorithm`. Version 3.0 files then give the median and percentiles of what was
  actually paid over the last year.
- **Payer and plan names are not standardised.** "BCBS", "Blue Cross Blue Shield of Texas",
  "ANTHEM BLUE CROSS [12345]" — each hospital names its contracts its own way, and the bracketed
  numbers are often its internal plan ids.
- **One file often covers several hospitals**, and one hospital can appear in several health
  systems' lists. `hospital_name` is the name in the file's header; `hospital_prices_files` has
  every location and address the file says it covers.
- **`state` is the state of the license in the file header**, which is almost always where the
  hospital is.

## How it is kept up to date

`update/run.sh` runs on the 2nd of every month: the crawl again, every listed file fetched again
with a conditional GET, and new content loaded. Hospitals have to update their files at least once
a year and many do it monthly, often under a new URL with the date in its name.

A run is resumable at the file. Its date is its identity: the crawl of a date is not repeated once
recorded, a URL with a fetch row for that date is not fetched again, and content already in
`hospital_prices_files` is not loaded again. The charges insert for each file has a query id
derived from the file and its parts are dropped by name before it runs, so a load that died half
way is undone and redone rather than doubled; the monitor checks every file's ledger row count
against the table.

A copy of every new file, compressed with zstd, is kept under `raw/hospital_prices/<sha256>.zst`
in the bucket, so the originals survive their replacement on the hospital's website and the
dataset can be rebuilt with a better parser without asking the hospitals again.

## Example queries

See `queries/`. What an MRI of the brain costs in each state:

```sql
WITH current AS (
    SELECT file_id FROM hospital_prices_files
    WHERE sha256 IN (
        SELECT argMax(sha256, fetched_at) FROM hospital_prices_fetches
        WHERE run_date = (SELECT max(run_date) FROM hospital_prices_fetches) AND sha256 != ''
        GROUP BY url)
)
SELECT state, uniqExact(hospital_name) AS hospitals,
       round(quantile(0.1)(negotiated_dollar)) AS p10,
       round(median(negotiated_dollar)) AS median,
       round(quantile(0.9)(negotiated_dollar)) AS p90
FROM hospital_prices_charges
WHERE code_type = 'CPT' AND code = '70553'
  AND negotiated_dollar BETWEEN 1 AND 100000
  AND file_id IN current
GROUP BY state
ORDER BY median DESC;
```

## See also

- [CMS hospital price transparency](https://www.cms.gov/hospital-price-transparency) and the
  [template and data dictionary](https://github.com/CMSgov/hospital-price-transparency).
- [Patient Rights Advocate's compliance reports](https://www.patientrightsadvocate.org/), on how
  many hospitals actually comply.
