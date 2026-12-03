# open_policing — 230 million US police stops, standardised

Every location of the Stanford Open Policing Project: traffic and pedestrian stops by 89 state
patrols and city police departments, obtained through public-records requests and cleaned into one
schema - who was stopped, when and where, whether they were searched, what was found, and the
outcome.

- Source: [openpolicing.stanford.edu/data](https://openpolicing.stanford.edu/data/), files in the
  Stanford Digital Repository items [yg821jf8611](https://purl.stanford.edu/yg821jf8611) (2020
  release, all locations) and [wb225bk3255](https://purl.stanford.edu/wb225bk3255) (2023 update
  of 12 locations)
- License: [Open Data Commons Attribution License (ODC-BY
  1.0)](https://opendatacommons.org/licenses/by/1-0/), stated on the data page ("The Stanford Open
  Policing Project data are made available under the Open Data Commons Attribution License") and
  as the license of both repository items. Cite Pierson et al. (2020), A large-scale analysis of
  racial disparities in police stops across the United States, *Nature Human Behaviour* 4.
- Updates: none. The project stopped collecting in 2020; the 2023 release ("v5") updated 12
  locations and was the last. The dataset is static.

## Tables

| Table | Rows | Description |
|---|---|---|
| `open_policing_stops` | 230,277,175 | one row per stop, 89 locations |
| `open_policing_files` | 89 | one row per location: its file, the columns it had, its stop count |

## Coverage differs by location

Each agency recorded different things. The schema is the project's standardised superset (about
70 columns), and a column a location's agency did not provide is NULL - or empty, for text - for
every one of its stops. `open_policing_files.columns` lists what each file had
([queries/01](queries/01_what_is_loaded.sql)), and the project's
[README](https://github.com/stanford-policylab/opp/blob/master/data_readme.md) has a section per
location on what its numbers mean; read it before reading a trend. Location-specific columns the
project passed through (`raw_*` in the files, 159 distinct names) are in the `raw` map, keyed
without the prefix.

```sql
SELECT subject_race, round(avg(search_conducted), 4) AS search_rate,
       round(countIf(contraband_found) / countIf(search_conducted), 3) AS hit_rate
FROM datasets.open_policing_stops
WHERE location_id = 'ct_statewide' AND type = 'vehicular' GROUP BY subject_race
```

The project removed or hashed identifying fields before release: officer ids are hashed, and
dates of birth and names are not published.

## How the load works

The catalogue is the two repository items' JSON records (purl.stanford.edu/<druid>.json), which
list every file with its size and MD5 - not the HTML page, which no longer links Pittsburgh
(`pa_pittsburgh`), still in the 2020 item. For each location the newest item's file wins. Each
location is one unit: the zip is downloaded and checked against its MD5, read in place
(`file('x.zip :: y.csv')`, nothing unpacked), staged in a table of its own, and moved in only if
the staged count equals the rows Python's csv module counted in the file. The ledger row is
written after the move; a run that died in between finds the location's rows on the next start
and records them instead of loading them twice.

The files are read positionally, with each file's header mapped to the standardised columns by
name. A header column that is neither standardised nor `raw_*` stops the load, so a renamed
column cannot silently become an empty one. R wrote the files: `NA` becomes NULL (or ''),
`TRUE`/`FALSE` booleans, and every typed value is converted by a function that fails on anything
it cannot parse rather than returning NULL.

Two columns in the files are not in the project's documentation and are kept as standardised
columns: `charged_speed` (one location) and `contraband_alcohol` (five). The documentation's
`reporing_area` is spelled `reporting_area` in the file that has it.

Size: 4.8 GB of zips, 40 GB of CSV. The largest locations are California statewide (31.8 M
stops), Texas statewide (27.4 M) and North Carolina statewide (20.3 M).
