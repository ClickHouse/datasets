# ucdp — every recorded event of organised violence since 1989, and every armed conflict since 1946

The Uppsala Conflict Data Program's datasets: 418 thousand geocoded events of organised violence
with their death tolls (GED, 1989 to last year), every monthly near-real-time release since 2018
that covers the months since (UCDP Candidate, 486 thousand event rows in 132 releases), and the
conflict-, dyad- and actor-year datasets built on them, back to 1946.

- Source: [ucdp.uu.se/downloads](https://ucdp.uu.se/downloads/)
- License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), stated on the downloads
  page: "All datasets are free of charge and licensed under CC BY 4.0 — you are free to use and
  redistribute them provided you cite the relevant publications listed with each dataset." The
  citations are in each table's comment.
- Updates: weekly check; UCDP publishes a candidate release a month on no fixed day, a
  cumulative re-issue of the year so far every quarter or so, and the yearly datasets each June

## Tables

| Table | Rows | Description |
|---|---|---|
| `ucdp_ged` | 417,968 | Georeferenced Event Dataset 26.1: one row per event, 1989-2025 |
| `ucdp_ged_candidate` | 485,748 | every UCDP Candidate release since 2018-01 (132), each kept whole and labelled |
| `ucdp_conflicts` | 2,816 | UCDP/PRIO Armed Conflict Dataset: state-based conflict-years, 1946-2025 |
| `ucdp_dyads` | 3,518 | the same conflicts by pair of opponents, dyad-years |
| `ucdp_nonstate` | 1,821 | non-state conflicts (neither side a government), dyad-years since 1989 |
| `ucdp_onesided` | 1,408 | one-sided violence against civilians, actor-years since 1989 |
| `ucdp_battle_deaths` | 2,081 | battle-related deaths per state-based dyad-year since 1989 |
| `ucdp_battle_deaths_conflict` | 1,650 | the same per conflict-year |
| `ucdp_actors` | 1,928 | every actor in any UCDP dataset, with names and lineage |
| `ucdp_files` | 140 per build | which files each build read and how many rows each held |

## The two event tables

GED is UCDP's reviewed, yearly product; it stops at the end of the previous year. The candidate
releases are the same coding, published monthly with about a month's lag and revised by a
cumulative re-issue every quarter. Every release is kept, so the current year's picture is the
newest cumulative release plus the monthly releases after it
([queries/02](queries/02_organized_violence_by_year.sql)), and a candidate event can be followed to
its final form in GED by `id` ([queries/03](queries/03_how_much_candidate_estimates_change.sql)):
over 2018-2025, 11-25% of the events in monthly releases were later dropped, and the tolls of
those that survived moved by between -32% and +25% in a year's total.

```sql
SELECT year, sum(best) AS deaths FROM datasets.ucdp_ged
WHERE type_of_violence = 1 GROUP BY year ORDER BY deaths DESC LIMIT 3
```

| year | deaths |
|---|---|
| 2022 | 285,324 |
| 2021 | 200,226 |
| 2024 | 155,255 |

State-based conflict was deadlier in 2022 than in any year since GED begins.

## Codes

`type_of_violence` 1 state-based, 2 non-state, 3 one-sided (and 4, unclear, in candidate releases
of 2018-2020). `where_prec` 1 (exact place) to 7 (only the country or a sea); `date_prec` 1 (exact
day) to 5 (a span longer than a month). In the yearly tables `incompatibility` is 1 territory, 2
government, 3 both; `type_of_conflict` 1 extrasystemic, 2 interstate, 3 intrastate, 4
internationalised intrastate; `region` 1 Europe, 2 Middle East, 3 Asia, 4 Africa, 5 Americas. The
`gwno_*` columns are Gleditsch-Ward country codes. The codebooks on the downloads page have the
rest.

## How the load works

About 650 MB of CSV in 140 files, which ClickHouse reads in seconds, so there is no incremental
path: the update reads the downloads page and the older-versions page every week, and when the
list of files changes every table is rebuilt from local copies through a staging table and
swapped in. Each staged table must hold exactly the rows counted from its files by Python's csv
module before anything is swapped.

What the source does that the loader handles:

- **Three shapes of candidate file.** Most have the 49-column header; v24_0_10 adds a leading
  `#` column of row numbers and v24_0_1 has no header at all. Each file's first line is
  classified and read positionally; anything else stops the build.
- **Wrong and dead links.** The older-versions page's "26.0.9 CSV" link points at the 26.0.8
  file, and "26.01.26.10 CSV" 404s. Monthly names are probed directly as well (that is how 26.0.9
  is found), and a linked file that 404s is skipped with a warning; more than three stop the build.
- **Placeholder ids.** Candidate releases carry ids such as `XXX490` or `2-XXX482` for actors and
  conflicts not yet coded, so the `*_dset_id` columns are strings.
- **Mixed booleans and lists.** `active_year` is `true`/`false` in GED and `1`/`0` in older
  candidate releases; side ids, country codes and regions are comma-separated lists (with doubled
  spaces and trailing commas), read into arrays.
- **The actor list is Windows-1252, not UTF-8,** and has 59 entirely empty rows; it is converted
  and they are dropped.
- **GED has line breaks inside quoted fields,** so its 506,625 lines are 417,968 events.

Left as published, and documented in the monitor: in GED 26.1, `low` exceeds `best` for 1,419
events and `best` exceeds `high` for 3,691; 80 events have latitude and longitude the wrong way
round relative to their own `geom_wkt`; and 3 candidate events have `priogrid_gid` -1 and no
coordinates.

Not loaded: previous yearly versions of GED and of the conflict datasets (each version
supersedes the last; the current one covers the whole history), and UCDP's smaller specialised
datasets (peace agreements, external support, conflict termination, the organised-violence
country-year aggregation and others), which are not event or conflict data in the sense above.
