# MSHA — every US mine, inspection, violation, penalty, accident and dust sample since 2000

The Mine Safety and Health Administration's Open Government Data, all twenty data sets: every coal
and metal/non-metal mine under its jurisdiction since 1970 with its operators and controllers;
every inspection, citation and order since 2000 with the penalty assessed, contested and paid;
every accident, injury and illness operators reported; quarterly employment and coal production
by mine; and the health samples - respirable coal dust, quartz, noise, and air contaminants at
metal/non-metal mines. Everything joins on `mine_id`; inspections and violations on `event_no`,
violations and penalties on `violation_no`.

- Source: <https://arlweb.msha.gov/OpenGovernmentData/OGIMSHA.asp> - twenty zips under
  `https://arlweb.msha.gov/OpenGovernmentData/DataSets/`, each one pipe-delimited text file
  with a header, and a definition file per data set
- Coverage: everything MSHA publishes, complete. Mines since 1970; inspections, violations,
  accidents, production and samples since 1 January 2000 (MSHA's own start); 107(a) orders since
  July 2010
- Size: 620 MB of zips, 5.5 GB unpacked, 18.06 million rows, 490 MiB stored (measured from the
  files of 2026-11-27)
- Updates: weekly. MSHA regenerates every file on Friday as a complete replacement; the update runs
  on Saturday and reloads each table whose zip changed
- License: US federal government work, public domain (17 U.S.C. § 105). MSHA publishes these
  under the Open Government Directive for exactly this kind of reuse

## Tables

| Table | Rows (2026-11-27) | Description |
|---|---|---|
| `msha_mines` | 92,143 | every mine since 1970: status, operator, controller, commodity, location, size |
| `msha_address_of_record` | 91,847 | each mine's mailing address of record (not its location) |
| `msha_controller_operator_history` | 170,606 | who operated and controlled each mine, and when |
| `msha_inspections` | 1,166,272 | every inspection since 2000: type, dates, areas examined, hours |
| `msha_violations` | 3,116,520 | every citation, order and safeguard since 2000 (Form 7000-3) |
| `msha_assessed_violations` | 3,050,223 | the civil penalty of each violation and how it was computed (30 CFR 100) |
| `msha_contested_violations` | 453,978 | violations contested before the Review Commission, original against decided |
| `msha_civil_penalty_dockets` | 483,848 | civil penalty dockets and their decisions |
| `msha_conferences` | 162,756 | safety and health conferences on contested citations |
| `msha_orders_107a` | 3,885 | imminent-danger withdrawal orders since July 2010 |
| `msha_accidents` | 276,112 | every accident, injury and illness report since 2000 (Form 7000-1), with narrative |
| `msha_mines_prod_quarterly` | 2,784,594 | employees, hours and coal production by mine, subunit and quarter |
| `msha_mines_prod_yearly` | 659,479 | the same by year |
| `msha_contractor_prod_quarterly` | 1,373,247 | contractors' employees, hours and production by quarter |
| `msha_contractor_prod_yearly` | 281,720 | the same by year |
| `msha_coal_dust_samples` | 3,053,313 | respirable coal dust samples, gravimetric and (since 2016) CPDM |
| `msha_quartz_samples` | 234,574 | quartz analysis of coal dust samples |
| `msha_personal_health_samples` | 319,332 | contaminant exposure samples on metal/non-metal miners |
| `msha_area_samples` | 8,927 | contaminant samples at metal/non-metal mine locations |
| `msha_noise_samples` | 278,004 | noise dose surveys and the hearing protection in use |
| `msha_files` | 20 per week loaded | the ledger: which zip each table was loaded from |

Column names are MSHA's, lower-cased; every column's comment is MSHA's definition, verbatim.
Codes and their descriptions are kept side by side, as MSHA publishes them, including its
placeholders (`?`, `NO VALUE FOUND`).

## How it is loaded, and the traps in the files

`layouts.tsv` is the schema: for each table, each header name in MSHA's file, the column it
loads into, and its type. Each week every zip is downloaded, its single file unpacked, its header
compared with `layouts.tsv` (a column added, removed or renamed refuses that table, naming the
difference), and every typed value checked to convert before a staging table is filled and
swapped in. A zip whose SHA-256 is already in the ledger is skipped.

- **The quoting is not CSV.** Text is quoted, but a quote inside a value is not doubled
  (`...to plant""|"Good Year"`), so a CSV reader runs one field into the next; and a quoted value
  can contain a `|`. The loader reads a quoted field up to the first `"|`, an unquoted one up to
  the next `|`, and that parses every line of every file to its header's field count.
- **The encoding is per line.** Most lines are UTF-8 (or ASCII); 1,429 lines across thirteen
  files are Windows-1252 (`Hipódromo` as one byte 0xF3, an en dash as 0x96). No line mixes the
  two, so each non-UTF-8 line is converted whole. Some double-encoded text (`Ã‚Â°`) and `¿` standing
  in for apostrophes are in MSHA's data as served and are left alone.
- **The headers drift from the definition files.** Nine of twenty files name columns differently
  from their definition files (`SUM(TOTAL_INSP_HOURS)`, `CASS_NUM` for `CASSETTE_NO`, `C_M_IND`
  for `COAL_METAL_IND`); the file's names are used, and the definition's descriptions are attached
  by meaning. `contested_violations.issuing_field_office` has no definition at all.
- **The definition types are Oracle's, not the data's.** Penalty points are `VARCHAR2` and always
  integers, concentrations `VARCHAR2` and decimal; every identifier stays a string to keep its
  leading zero (`mine_id` `'0100003'`). Times (`accident_time`, `0740`) are kept as the HHMM
  strings they are. Dates are `Date32` from `MM/DD/YYYY` (some files drop the leading zeros).
- **107(a) orders are an Excel report**, not a data set: `sep=|`, a title and a "Data as of"
  line before the header, display names for columns and a tab inside the quotes before every
  identifier. The loader finds the header by content and strips the tabs.
- **Keys are not quite keys.** One inspection event number appears twice and 51 violation
  numbers twice in MSHA's own files; they are loaded as they are.
- `DustData-1986-2016.zip` (a historical quartz file) is linked only from a commented-out part of
  the page and answers 404; it is not published, so it is not here.

## People in the data

These are records of regulated businesses and of the government's enforcement, published by MSHA
for public accountability. Injured miners are never named (MSHA does not publish names in the
accident or sample files; the miner in `msha_quartz_samples` is an internal number). Operators,
controllers and violators are named because they are the regulated parties, and some are
individuals (a sole proprietor's controller name is a person's name); judges in the docket tables
are Review Commission officials named in their official capacity. `msha_address_of_record` is the
mailing address the operator filed for the mine, with the contact given only as a job title.

## Example queries

See [`queries/`](queries/).
