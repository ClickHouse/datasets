# fara — every registered foreign agent in the United States since 1942

The register kept under the Foreign Agents Registration Act: 7,114 registrants (the law firms,
PR agencies, lobbyists and individuals who work for foreign governments, parties and companies),
the 17,804 foreign principals they have reported working for, the 44,817 people who filed
short forms as their employees, and an index of the 155,067 documents they have filed — active
and terminated alike, from 1942 to yesterday.

- Source: [FARA bulk data](https://efile.fara.gov/ords/fara/f?p=API:BULKDATA), US Department of
  Justice, National Security Division, FARA Unit
- Licence: **public domain**. "Unless otherwise indicated, information on Department of Justice
  websites is in the public domain and may be copied and distributed without permission"
  ([justice.gov/legalpolicies](https://www.justice.gov/legalpolicies)).
- Updates: daily; the FARA Unit regenerates all four files every morning

## Tables

| Table | Rows | Description |
|---|---|---|
| `fara_registrants` | 7,114 | one per registration, with registration and termination dates |
| `fara_foreign_principals` | 17,804 | one per registrant–principal relationship, with the country represented |
| `fara_short_forms` | 44,817 | one per person working for a registrant |
| `fara_registrant_docs` | 155,067 | one per filed document, with its PDF URL |
| `fara_files` | 4 per build | which bulk files each build read, their records and inserted rows |

Everything joins on `registration_number`.

## What is in it

FARA requires anyone in the US acting "at the order, request, or under the direction or control"
of a foreign principal in a political or quasi-political capacity — lobbying, public relations,
political consulting, fund-raising — to register with the Justice Department and disclose the
relationship, the activities and the money. Diplomats, and since 1995 most commercial lobbying
registered under the Lobbying Disclosure Act instead (see `senate_lda`), are exempt, so this is
the register of explicitly political foreign work.

```sql
SELECT country, count() AS active_principals, uniqExact(registration_number) AS agents
FROM datasets.fara_foreign_principals
WHERE foreign_principal_termination_date IS NULL
GROUP BY country ORDER BY active_principals DESC LIMIT 5
```

| country | active_principals | agents |
|---|---|---|
| JAPAN | 53 | 49 |
| SAUDI ARABIA | 36 | 29 |
| QATAR | 34 | 32 |
| UNITED ARAB EMIRATES | 32 | 29 |
| KOREA, SOUTH | 26 | 21 |

The decade a relationship began tells its own history ([queries/02](queries/02_principals_by_decade.sql)):
West Germany and the USSR in the 1940s, Cuba in the 1950s, Japan from the 1960s to the 1990s, and
Ukraine, Saudi Arabia and the UAE in the 2020s.

`fara_registrant_docs` is an index, not the documents: they are PDFs, most of them scans, at the
URL in each row. About 28,000 documents stamped before 2008 were never digitised and carry the
literal `Available-FARA-Public-Office` instead of a URL. The supplemental statements — the
six-monthly reports of what an agent did and was paid — exist only as these PDFs; the money is
not in the bulk data in any structured form.

## Caveats

- **Names are as filed.** The same person filing short forms for three firms is three rows, and
  so is the same principal hired through three agents. Countries are in capitals in the spelling
  of the day (`USSR`, `KOSOVA`, `GERMANY, FEDERAL REPUBLIC OF`).
- **Registration 5769 appears twice** in the registrants file, with two termination dates; both
  rows are kept.
- **A few dates are impossible** — a document stamped in the year 0200 — and are kept as written;
  the dates go back to 1942, so the columns are `Date32`.

## How the load works

The four CSVs (35 MB unzipped) are downloaded every day, and every table is rebuilt from them
through a staging table and swapped in. All four are staged and checked before any is swapped,
so a failure leaves yesterday's tables in place, and nothing appends, so nothing can double.
`fara_files` records each file's Last-Modified, the records parsed from it and the rows the
insert wrote; the monitor checks the tables against those numbers.

The files are not quite CSV. They are Windows-1252, not UTF-8, and quotes inside values are not
escaped — 15 foreign principals contain a bare `"`, which makes a CSV reader split them into the
wrong number of fields. Every field is quoted, so the loader splits on the quoted separators
(`","` between fields, `"CRLF"` between records) instead, checks every record's width, and
compares the header name for name before reading by position. Values containing line breaks are
kept, with the breaks normalised to LF.
