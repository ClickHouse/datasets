# USGS mineral deposits — MRDS and every other deposit database on mrdata.usgs.gov

The USGS's databases of where minerals are: the **Mineral Resources Data System** (304,632 mines,
prospects and occurrences worldwide, the US covered in depth), its full relational form, the
**Alaska Resource Data File**, the mine and prospect symbols of every **USGS topographic map**, and
the eighteen grade-and-tonnage and deposit compilations behind the USGS deposit models — porphyry
copper, VMS, sediment-hosted copper and zinc-lead, MVT/SEDEX, Ni-Co laterites, podiform chromite,
carbonatites, rare earths, phosphate, potash and more.

- Source: [mrdata.usgs.gov](https://mrdata.usgs.gov/) — `mrds/mrds-csv.zip`, `mrds/rdbms-tab-all.zip`,
  `ardf/ardf.zip`, `usmin/state/usmin-<ST>.zip` (52), and `<compilation>/<name>-csv.zip`; 73 zips, 430 MB
- Rows: **304,632** sites in `usgs_mrds`; **7,035,496** records in `usgs_mrdata_records`
  (6,075,120 of them relational MRDS, 725,690 topographic-map features)
- Size: about 480 MB compressed in ClickHouse (446 MiB of it `usgs_mrdata_records`)
- Load: about ten minutes, full reload, staged and swapped
- Updates: a monthly HEAD of every download; a full reload only when a size, Last-Modified or ETag
  has moved, or the list of state downloads has. MRDS stopped systematic updates in 2011 and the
  newest compilation is from 2016, so in practice this rarely reloads
- License: **public domain** (works of the United States government)

## Tables

| Table | Rows | Description |
|---|---|---|
| `usgs_mrds` | 304,632 | The MRDS digest, one row per site: name, WGS 84 position, country/state/county, primary/secondary/tertiary commodities as arrays, development status, deposit type, ore and gangue minerals, host rocks, years of discovery and production, the USGS's completeness grade |
| `usgs_mrdata_records` | 7,035,496 | Every row of every table of every source, long form: `source`, `file` (the table), `row_number`, `record_id` (the key it joins on), a position where it has one, and every column in `fields` |
| `usgs_mrdata_sources` | 73 | The ledger: one row per download with its size, Last-Modified, ETag and the rows the parser read |

### Sources in `usgs_mrdata_records`

| source | What | Rows |
|---|---|---|
| `mrds` | MRDS relational dump (2019-03): 35 tables — Commodity, Materials, Names, Ownership, Production, Production_detail, Resources, Reference, Rocks, Ages, Coords, Location, Workings … — plus `About`, `Accession` and the data dictionary `Datadxny`; join on `record_id = toString(dep_id)` | 6,075,120 |
| `usmin_topo` | Prospect- and mine-related features on USGS topographic maps 1:24,000–1:250,000, one zip per state: `<ST>-point` (adits, shafts, prospect pits, quarries) and `<ST>-poly` (pits, tailings, disturbed ground, with the outline in `outline`) | 725,690 |
| `nicrpge` | PGE-Ni-Cr deposits and occurrences, bibliographic (OFR 2009-1045) | 64,540 |
| `vms` | Volcanogenic massive sulphide deposits of the world (OFR 2009-1034) | 40,156 |
| `podchrome` | Podiform chromite deposits (SIR 2012-5157) | 20,480 |
| `porcu` | Porphyry copper deposits of the world (OFR 2008-1155) | 14,716 |
| `sedznpb` | Sediment-hosted zinc-lead deposits (OFR 2009-1252) | 13,609 |
| `phosphate` | World phosphate mines, deposits and occurrences (OFR 2002-156) | 11,043 |
| `ree` | Rare earth element mines, deposits and occurrences (OF 02-189) | 10,210 |
| `potash` | Evaporite-related potash resources (SIR 2010-5090-S) | 9,801 |
| `major_deposits` | Major mineral deposits of the world (OFR 2005-1294) | 9,550 |
| `ardf` | Alaska Resource Data File, 7,425 sites (positions in NAD27) | 7,425 |
| `mineplant` | Active mines and mineral plants in the US (2003) | 6,785 |
| `asbestos` | Asbestos mines, prospects and occurrences, continental US (OFR 2011-1188) | 6,702 |
| `mineral_operations` | Mineral facilities outside the US (2010) | 6,478 |
| `sedau` | Sediment-hosted gold deposits (OFR 2014-1074) | 4,228 |
| `sedcu` | Sediment-hosted copper deposits (OFR 03-107) | 3,262 |
| `laterite` | Ni-Co laterite deposits (OFR 2011-1058) | 2,548 |
| `carbonatite` | Carbonatites, explored deposits of Nb and REE (OFR 2009-1139) | 1,996 |
| `sedexmvt` | MVT and clastic-dominated Pb-Zn deposits (OFR 2009-1297) | 1,033 |
| `copper_smelters` | World copper smelters (OFR 03-75) | 124 |

## Why one long table

The twenty-one databases share nothing but being lists of deposits: each has its own columns and
its own name for the key (`rec_id`, `rec_no`, `recno`, `gid`, `site_id`, `dep_id`). Typed, that is
about seventy tables, most of them two-column side tables of minerals or references. Long, it is
one table that answers *what does the USGS know about this place* in one query (see
`queries/06_everything_near_a_point.sql`), and any single source table is a
`WHERE source = … AND file = …` with its columns as `fields['name']`. Each compilation's own data
dictionary is in it too (`file = 'datadxny'`): the meaning, units and type of every column.

## Things to know

- **MRDS is historical.** Systematic updates stopped in 2011; operating status, ownership and
  production are as of the report each record came from. The geology does not go out of date.
- **Two vintages of MRDS.** The digest (`usgs_mrds`, mrds.csv) is dated 2022-08; the relational
  dump is 2019-03. They agree on all but a few hundred sites.
- **Positions:** `latitude`/`longitude` come from the table's own columns (for MRDS: `Coords`'
  WGS 84 pair, and `MRDS`) or from the shapefile for the topographic features. `datum` is what
  the download's `.prj` states; ARDF is NAD27, about 100 m from WGS 84 in Alaska.
- **ARDF is the dBASE version**, the only bulk form ARDF is published in, so its long text fields
  are cut at dBASE's 255 characters. The compilations ship the same main table as CSV and as a
  shapefile; the CSV is read and the truncated `.dbf` ignored.
- **Text encoding:** the older compilations are Windows-1252, not UTF-8; each file is decoded as
  UTF-8 if it is valid UTF-8, as Windows-1252 if not.

## What is not here, and why

- **The USMIN Mineral Deposit Database proper** — the national critical-mineral deposit files
  (`USGS_<Commodity>_US_CSV.zip` for REE, cobalt, lithium, graphite, tungsten and nine more) — and the
  global critical-minerals compilation PP 1802. They are published only on ScienceBase, which
  answers automated clients with **HTTP 403 and `cf-mitigated: challenge`** (checked 2026-11-29).
- **NURE and the geochemistry, geophysics and geology datasets** on the same server: not deposit
  databases.
- Assessments (NMRA 1998, undiscovered copper), mining claims, mine photographs and state mineral
  production values: tracts, claims and statistics rather than deposits.

## Attach

```sql
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table usgs_mrds usgs_mrds`.

## Example queries

See [`queries/`](queries/).
