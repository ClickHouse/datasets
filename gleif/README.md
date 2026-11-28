# gleif — every Legal Entity Identifier, who owns whom, and who will not say

The Global LEI Index: 3.5 million legal entities that hold a Legal Entity Identifier — the
20-character ISO 17442 code a company, fund or government body needs to trade in financial
markets — with their registered and headquarters addresses, legal form and status; the parent
relationships they report; the reasons the others give for reporting none; and the ISINs, BICs,
market codes and OpenCorporates ids mapped to them.

- Source: [GLEIF golden copy](https://www.gleif.org/en/lei-data/gleif-golden-copy-and-delta-files)
  (the [publishes API](https://goldencopy.gleif.org/api/v2/golden-copies/publishes/latest)) and
  [LEI mapping files](https://www.gleif.org/en/lei-data/lei-mapping)
  (`https://mapping.gleif.org/api/v2/<isin-lei|bic-lei|mic-lei|oc-lei>/latest`)
- Licence: **CC0 1.0** for the golden copy and the ISIN and OpenCorporates mappings — GLEIF's
  [terms of use](https://www.gleif.org/en/meta/lei-data-terms-of-use): "The data available through
  the Access Service are provided under the CC0 licence". The BIC and MIC mappings are SWIFT's,
  free for any use provided SWIFT's copyright notice goes with them; the notices and both licence
  agreements are in [LICENSE-gleif.txt](LICENSE-gleif.txt).
- Updates: daily rebuild from the newest golden copy (GLEIF republishes at 00:00, 08:00 and 16:00
  UTC); the mapping tables when a new file appears

## Tables

| Table | Rows (2026-11-28) | Description |
|---|---|---|
| `gleif_lei` | 3,510,704 | one per LEI: names, legal and headquarters address, legal form, register, status, events |
| `gleif_relationships` | 494,291 | child LEI → direct or ultimate parent, branch → head office, fund → manager / umbrella / master |
| `gleif_reporting_exceptions` | 6,513,454 | one per LEI per parent category it reports no parent for, with the reason |
| `gleif_lei_mappings` | 11,271,632 | ISIN 9.5 M, OpenCorporates 1.7 M, BIC 38,836, MIC 1,021 identifier → LEI pairs |
| `gleif_files` | per build | which file each table was built from, the record count GLEIF stated for it, and what loaded |

About 550 MB compressed; the source is 650 MB of zips. A full build reads them in under a
minute.

## What the data says

The index is the closest thing there is to a world register of companies that are active in
finance, and ownership is in it because regulators made it so: since 2017 every LEI holder must
name its direct and ultimate accounting parent, or file an exception saying why not. The largest
corporate family by LEI-holding subsidiaries is Morgan Stanley's, 1,017 entities in 43 countries
([queries/02](queries/02_largest_corporate_families.sql)).

```sql
SELECT legal_jurisdiction, count() AS entities,
       round(countIf(hq_country != legal_country) / entities, 2) AS run_from_elsewhere
FROM datasets.gleif_lei
WHERE entity_status = 'ACTIVE' AND entity_category != 'BRANCH' AND hq_country != ''
GROUP BY legal_jurisdiction HAVING entities > 5000 ORDER BY run_from_elsewhere DESC LIMIT 5
```

| legal_jurisdiction | entities | run_from_elsewhere |
|---|---|---|
| KY | 45,085 | 0.47 |
| VG | 34,189 | 0.22 |
| BS | 5,044 | 0.21 |
| LU | 56,958 | 0.12 |
| PA | 5,888 | 0.12 |

Nearly half of the Cayman Islands entities give a headquarters outside Cayman.

Two statuses, often confused: `entity_status` is whether the entity exists; `registration_status`
whether its LEI record is kept current. 35% of all LEIs are `ACTIVE`/`LAPSED` — the entity
exists but stopped paying for the annual renewal, so its record is as of the last time it did.
`'NULL'` is a literal value in the source for records that never had an entity status.

## Joins

- `gleif_relationships.start_lei` / `end_lei` → `gleif_lei.lei` (4 of 494,291 parents are not in
  the golden copy).
- `gleif_lei_mappings` (`scheme`, `identifier`) → `lei`: ISIN of a security → its issuer; BIC of a
  bank → its LEI; `OpenCorporates` id (`us_de/4386463`) → LEI.
- [opensanctions](../opensanctions/README.md) carries LEIs as the `leiCode` property of companies,
  so sanctioned companies join to their GLEIF record and from there to their parents and
  subsidiaries; its queries do that.

## How the load works

Each of the three golden-copy files is one CSV of 338, 54 or 12 columns inside a zip, and
clickhouse-local reads it straight out of the archive. The columns are read by position, but
every position is looked up by its exact name in the file's own header first (`gleif_resolve` in
[lib.sh](lib.sh)), so a renamed or reordered column fails the build rather than filling a column
with something else or with nothing. Each table is built in a staging table, checked against the
record count the publishes API states for that file — exactly — and swapped in. A replace cannot
double-count, and the ledger row is written after the swap.

What was left out, on purpose:

- **Repeated elements past the fifth.** The CSV flattens other names, addresses, successor
  entities and legal-entity events into five numbered slots each; the JSON and XML editions have
  them all. 1,138 entities fill all five name slots and 21,695 all five event slots, so a few of
  those have more than the table holds. The CSV is 490 MB against 1.1 GB for the others, and the
  JSON is one 10 GB pretty-printed document.
- **The affected-fields list of each legal-entity event** (which XPath fields an event changed),
  five slots of five per event.
- **History.** Every golden copy since 2018-02-09 is still downloadable — 9,644 publishes, three
  a day — but each is a full copy (110 MB of zip in 2018, 490 MB now), so the history is ~1 TB of
  zips and about eight billion rows of LEI records, mostly unchanged from one day to the next.
  The daily delta files that would make it cheap only exist for recent publishes. Not loaded.

Traps in the source, measured 2026-11-28:

- 256 LEIs fail the ISO 17442 mod-97 check digits: pre-standard LEIs issued in 2012.
- Creation dates include `0001-01-01` and `1000-01-01` placeholders, and real dates before 1900.
  `entity_creation_date` is a Date32, which on current ClickHouse reaches back to year 1;
  `entity_creation_date_text` keeps the date as published for versions whose Date32 starts at 1900.
- Timestamps come as `...T16:33:00.000Z`, `...T00:00:00Z` and `...+02:00`; all are stored in UTC,
  so a date given as local midnight in Europe reads as 22:00 or 23:00 the day before.
- The BIC file repeats a BIC for several LEIs (38,836 pairs, 38,791 BICs).
