# usaspending — every federal contract and grant transaction since fiscal year 2001

All of USAspending.gov's award data at transaction level: every contract action reported to the
Federal Procurement Data System and every grant, loan, direct payment and insurance award reported
to the Financial Assistance Broker Submission since October 2000 — about 110 million contract
transactions with 297 columns each and 135 million assistance transactions with 116, plus the
fiscal years 2001-2006 that the archive leaves out.

- Source: [USAspending award data archive](https://files.usaspending.gov/award_data_archive/)
  (FY2007 onwards) and USAspending's
  [bulk download API](https://api.usaspending.gov/docs/endpoints) (FY2001-2006), US Department of
  the Treasury, Bureau of the Fiscal Service
- License: **public domain** — works of the US Government (17 U.S.C. 105), published by the
  Treasury under the DATA Act for public use; USAspending's own code is released under
  [CC0](https://github.com/fedspendingtransparency/usaspending-api/blob/master/LICENSE). No
  registration or key.
- Updates: USAspending regenerates the archive about once a month; the update checks daily and
  rebuilds both tables when a new generation is complete

## Tables

| Table | Rows | Description |
|---|---|---|
| `usaspending_contracts` | ~115 M | one per contract transaction (award, order or modification) |
| `usaspending_assistance` | ~140 M | one per financial assistance transaction |
| `usaspending_files` | 54 per generation | which file each fiscal year came from, its rows, and USAspending's own count |

Both tables are sorted by `(awarding_agency_code, recipient_parent_uei, recipient_uei,
action_date)`, so a question about one agency, one company or one company within an agency reads
a small part of them.

## What is in it

A row is a **transaction**: a new award or one modification of one. Spending is
`federal_action_obligation`, summed — modifications that add money are positive, de-obligations
negative. The columns describing the whole award (`total_dollars_obligated`,
`current_total_value_of_award`, `potential_total_value_of_award` and so on) repeat on every
transaction of the award, as of the archive date, and summing them counts each award once per
modification.

```sql
SELECT recipient_parent_name, round(sum(federal_action_obligation) / 1e9, 1) AS billion_usd
FROM datasets.usaspending_contracts
WHERE action_date_fiscal_year = 2008
GROUP BY recipient_parent_name ORDER BY billion_usd DESC LIMIT 5
```

Contracts carry what was bought (`product_or_service_code`, `naics_code`), how it was competed
(`extent_competed_code`, `number_of_offers_received`, `type_of_set_aside`), and ninety
`t`/`f` business-type flags of the recipient as `Bool`. Assistance carries the programme
(`cfda_number`, the Assistance Listing), the type (`assistance_type_code`: grants, loans, direct
payments, insurance; the codes `F001`-`F010` begin in FY2026, 12% of that year's rows), loan face values and subsidy costs, and the recipient's business types.
Both carry the awarding and funding agency, sub-agency and office, the recipient with its UEI and
parent, both addresses and congressional districts, the place of performance, the Treasury and
federal accounts and object classes that funded the award, COVID-19 and infrastructure-act
supplemental amounts, and the five most highly compensated officers where reported.

## Caveats

- **Individuals are aggregated or redacted.** Payments to individuals appear either as aggregate
  records (`record_type_code` 1: one per programme, county and month) or with the recipient
  `REDACTED DUE TO PII` and no UEI.
- **The fiscal year runs October to September**: FY2025 is 2024-10-01 to 2025-09-30.
  `action_date_fiscal_year` is the year of `action_date`, and every row of a fiscal year's file
  carries it — the loader checks.
- **Dates are as reported**, including typos: a performance period starting 9008-09-22, ending
  1008-09-10. The columns are `Date32`, which holds them as written.
- **The current fiscal year is a few weeks behind** the live site: the archive is regenerated
  monthly, and the API counts transactions reported since.
- **Not loaded**: the per-agency archive files (subsets of the `All` files), the monthly delta
  files (every generation is complete, so the tables are rebuilt rather than patched),
  sub-awards, and account-level (File A/B/C) data. USAspending's full PostgreSQL dump
  (`files.usaspending.gov/database_download/usaspending-db_20261106.zip`, 177 GB, plus a 5 GB
  subset) holds the same awards in database form and is not used.

## How the load works

The archive is an S3 listing: 4,855 objects, 97 GB, of which the loader reads the 42 files named
`FY<year>_All_<Contracts|Assistance>_Full_<generation>.zip` — 48 GB of zips, 365 GB of CSV in
members of a million rows each. All of them carry one generation date (20261106 for the
2026-11 one), because USAspending regenerates the whole archive at once; the update does nothing
until every fiscal year of a newer generation is there.

A generation is loaded one fiscal year at a time into a build table per kind: the year's zip is
downloaded (and checked against the size in the listing — truncated downloads that exit
successfully happen here), every CSV member's header is compared name for name with the table
definition and then streamed by position through clickhouse-local into a staging table of the
year's own, every value converted explicitly with any failed conversion stopping the load, and the
year's count compared with USAspending's own count from its API (closed years must agree to within
0.5%; FY2008 contracts differed by 99 rows in 4.5 million. A year that closed less than 180 days
before the archive was generated may be up to 15% short, never over: agencies are still reporting
into it, and FY2026 contracts were 7.3% short in the 2026-11-06 archive). The year then moves into the build table and is recorded in `usaspending_files`. When
every year is in, the build table replaces the live one and the ledger rows become `live`. A run
that stops resumes at the first year without a ledger row.

Fiscal years 2001-2006 are not in the archive; the loader asks USAspending's bulk-download API to
generate them (the same columns in the same order), keeps the files in its state directory and
the raw mirror, and asks again when they are more than 90 days old.

A full build downloads 48 GB and inserts about 250 million wide rows; budget a day.
