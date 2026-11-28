# companies_house — every live UK company, and who controls it

The UK register of companies from Companies House's free bulk products: every live company —
5.7 million, with registered office, type, status, incorporation date, nature of business (SIC),
accounts and confirmation-statement dates, charges and previous names — and every person with
significant control (PSC) ever recorded against them: 15.3 million records of who owns or
controls each company, current and ceased, including companies controlling companies, and the
beneficial owners of the overseas entities that own UK property.

- Source: Companies House, [Free Company Data Product](https://download.companieshouse.gov.uk/en_output.html)
  (monthly) and [People with significant control snapshot](https://download.companieshouse.gov.uk/en_pscdata.html)
  (daily); the company fields are listed in [freeDataProductDataset.pdf](https://resources.companieshouse.gov.uk/toolsToHelp/pdf/freeDataProductDataset.pdf),
  and the PSC records have the shape of the PSC resources of the Companies House public data API
- Licence: [Open Government Licence v3.0](https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/)
  for Companies House's own material, and the register itself is made available with no
  conditions: "Companies House imposes no rules or requirements on how the information on the
  public register is used" ([Our public task, copyright and Crown
  copyright](https://www.gov.uk/government/publications/companies-house-accreditation-to-information-fair-traders-scheme/public-task-copyright-and-crown-copyright)).
  Attribution: contains public sector information licensed under the Open Government Licence v3.0.
- Updates: daily for PSC (the snapshot is replaced every morning), monthly for companies (within
  five working days of each month end)

## Tables

| Table | Rows | Description |
|---|---|---|
| `companies_house_companies` | 5,734,779 | one row per live company, from the monthly snapshot |
| `companies_house_psc` | 15,264,666 | one row per PSC record per company, current and ceased: individuals, corporate entities, legal persons, super-secure, and overseas entities' beneficial owners |
| `companies_house_psc_statements` | 938,110 | statements filed instead of a PSC (no PSC, not yet identified, restrictions notices) and exemptions |
| `companies_house_builds` | 1 per table per build | which snapshot each table holds, with the source's own counts |

PSC counts are of the snapshot of 2026-11-28; the company count is of the July 2026 snapshot.

## Following ownership

A corporate PSC carries the register it is on (`place_registered`, `country_registered`) and its
number there (`registration_number`). For a UK parent that number is a company number, so the
PSC table joins back onto the company table and onto itself:

```sql
-- the parent of one company: Tesco Holdings Limited, registration_number 00243011
SELECT company_number, name, registration_number, natures_of_control
FROM companies_house_psc
WHERE company_number = '00519500' AND ceased_on IS NULL      -- Tesco Stores Limited
```

Registration numbers are typed by whoever filed them, so pad England and Wales numbers to eight
digits before joining ([queries/04](queries/04_largest_corporate_groups.sql) does). Foreign
parents stop the chain at the UK border: their register is named but not linked.

## About the individuals

The PSC register publishes, by law and for exactly this purpose, the name, nationality, country
of residence, month and year of birth (never the day) and a correspondence address of everyone
who controls a UK company. Those fields are kept as Companies House publishes them. People at
serious risk can have their details suppressed — those are the `super-secure` records, which say
only that a PSC exists — and residential addresses are never on the public register. The example
queries aggregate (by country of residence, by nature of control, by corporate parent); none looks
up or profiles an individual. `notifications_id` is Companies House's own identifier for a PSC
across its records, kept because it is how the same corporate parent is recognised across
hundreds of subsidiaries.

## What is not in it

- **Dissolved companies.** The company product lists live companies only (active, dormant, in
  liquidation, being struck off). A company that has been dissolved simply drops out of next
  month's snapshot, and there is no bulk file of dissolved companies. Its PSC records stay in the
  PSC snapshot.
- **History of the company product.** Companies House publishes only the latest snapshot and
  says each file is overwritten. Old snapshots are not linked from anywhere; the Internet
  Archive holds about twenty irregular ones since 2018. This table is the current month; the
  dates in it (`incorporation_date`, `previous_name_dates`, accounts dates) are the history there
  is.
- **Officers (directors and secretaries).** There is no free bulk officers file: Companies
  House's data products are the company, accounts and PSC products only, and officer
  appointments are available one company at a time through its REST API. Not loaded.
- **Accounts.** The Accounts Data Product publishes every electronically filed set of accounts
  as an individual inline-XBRL (HTML) or XBRL document — daily zips of 75-110 MB kept for 60
  days, and monthly zips for the previous year; nothing older. These are documents, not data:
  turning them into figures means parsing each one's tagged facts, with their contexts, units,
  scales and signs, against the UK taxonomies, and about three in four filers are micro-entities
  whose accounts tag a handful of balance-sheet lines. It is a worthwhile dataset of its own
  (a facts table of a few hundred million rows a year), and a different job from this one, so it
  is left out rather than half done.
- **The PSC `preferred_name`** that identity verification adds, and the record `etag`.

## How the load works

Both products are whole snapshots, so each build replaces its tables through staging and swaps
them in; nothing is appended and nothing can double. The daily update asks each page which file
is current and rebuilds whichever has a new date.

**PSC.** The 2.7 GB zip holds one 15 GB JSON-lines file, which clickhouse-local reads straight out
of the zip. Its last line is a totals record — persons of significant control, statements,
exemptions, as Companies House counts them — and the build checks every record kind against it
before loading, and the staged counts against it after; a record of a kind the loader does not
know stops the build.

**Companies.** One CSV of 55 columns, read by position with every column a String, after the
header is compared verbatim with the expected one (it has stray leading spaces in some names,
which is one reason not to read it by name). Dates are dd/mm/yyyy and go back to the 1850s, so
they are Date32. The file has stray blank lines — the July 2026 one has one after a company
whose tenth previous name contains a line break — which a CSV reader takes for a one-column row
and stops at; blank lines are counted and skipped, and a row with no company number that is not
blank stops the build.

**The site goes down with HTTP 200.** On 2026-11-28 `en_output.html` and the monthly accounts
page answered a "Service Unavailable" page with status 200 for hours, and the snapshot's file
name returned 404. The loader reads the page for the one link it expects and stops, quoting the
page, when it is not there — an outage never reads as "no new snapshot".
