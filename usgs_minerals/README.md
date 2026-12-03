# USGS mineral statistics — a century of US mineral supply and demand, and world production by country

The USGS National Minerals Information Center's historical statistics, one number per row:

- **Data Series 140** — *Historical Statistics for Mineral and Material Commodities in the United
  States*: 92 workbooks covering about 120 commodities (some workbooks hold several — clays,
  titanium, wood), a row per year from 1900 or when records begin to 2021–2023, with production,
  imports, exports, stocks, apparent consumption, unit value in current and constant-1998
  dollars, and world production.
- **Data Series 896** — *Historical Global Statistics*: world production by country since 1990 for
  aluminum (bauxite, alumina, primary metal), cadmium, copper (mine, refinery), iron and steel,
  lead and salt.

- Source: [DS140](https://www.usgs.gov/centers/national-minerals-information-center/historical-statistics-mineral-and-material-commodities),
  [DS896](https://www.usgs.gov/centers/nmic/historical-global-statistics-mineral-and-material-commodities)
  — one `.xlsx` per commodity, linked from those pages
- Rows: **~137 k** values from 136 worksheets; 98 workbooks, 5 MB, a few minutes to load
- Updates: monthly full reload (the USGS revises a few workbooks a year, each under a new file name)
- License: **public domain** (works of the United States government)

## Tables

| Table | Rows | Description |
|---|---|---|
| `usgs_minerals_series` | ~137 k | One value: series, commodity, country (DS896), statistic, unit, year, value — and `value_text` when the cell was a symbol |
| `usgs_minerals_files` | 136 | One worksheet: its URL, title block, general unit, the workbook's own last-modification date, every footnote, and how many values were read (the ledger the monitor checks the series table against) |

## Reading the numbers

- **Units.** `unit` is what a column header states (`$/t`, `98$/t` — constant 1998 dollars —
  `gross weight`). When it is empty the number is in the workbook's general unit, given in
  `units_note`: nearly always metric tons, of contained metal or of gross weight as it says.
- **Symbols are kept, not guessed.** `NA` not available, `W` withheld to avoid disclosing company
  data, `XX` not applicable, `E` estimated: `value` is NULL and `value_text` holds the symbol.
  DS896's `--` is defined as zero in every legend, so it is 0 with `--` kept in `value_text`.
- **DS140 is the United States** (`country` empty), except columns whose statistic says *World*.
  DS896 rows include the source's own `World` total; exclude it before summing countries.
- **Footnotes** are in `usgs_minerals_files.footnotes`; `header` in the series table keeps the
  superscript digits that point at them.

## What is not here, and why

- **Mineral Commodity Summaries data releases** (the yearly world mine production and reserves by
  country for ~90 commodities, e.g. MCS 2026, [doi:10.5066/P1WKQ63T](https://doi.org/10.5066/P1WKQ63T)).
  They are published only on ScienceBase, and `www.sciencebase.gov` answers this collection's
  client — item pages, the JSON API and file downloads alike — with **HTTP 403 and
  `cf-mitigated: challenge`** (a Cloudflare browser challenge), checked 2026-11-29. The PDF is on
  pubs.usgs.gov, but the tables would have to be scraped out of a PDF. If ScienceBase opens up, the
  CSVs (`MCS20xx_World_Data.csv`, `MCS20xx_Commodities_Data.csv`) belong in this dataset as a third
  series.
- **Minerals Yearbook** tables: one legacy `.xls` per commodity, year and chapter, each with its own
  layout; not machine-readable as a whole.

## Attach

```sql
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table usgs_minerals usgs_minerals_series`.

## Example queries

See [`queries/`](queries/).
