# ACS PUMS — the microdata almost every American statistic comes from

Individual census records: age, income, occupation, commute, education, ancestry, disability,
language, veteran status and three hundred more columns, one row per person and one per housing
unit, deidentified and published for free download.

- Source: [Census Bureau PUMS](https://www2.census.gov/programs-surveys/acs/data/pums/)
- Coverage: 1-year files 2017–2024 (**no 2020**, see below) plus the newest 5-year file
- Updates: checked weekly; the Bureau publishes once a year
- License: US Government work, not copyrightable. The Census Bureau asks for attribution

## Tables

| Table | Rows | Description |
|---|---|---|
| `acs_pums_person` | ~40 million | one person: 303 columns |
| `acs_pums_household` | ~18 million | one housing unit: 252 columns |
| `acs_pums_variables` | ~4,000 | what every variable means, per vintage |
| `acs_pums_labels` | ~45,000 | what every code means — `SCHL='22'` is a master's degree |
| `acs_pums_files` | ~830 | the load ledger: one row per published zip |

## Why this one

The American Community Survey asks about 3.5 million addresses a year — roughly one household in
forty over five years — and PUMS is the answer sheets. It is the largest individual-level survey
microdata any government publishes without registration, and the raw material behind most of what
anyone says about Americans. [`lodes`](../lodes/) next door is bigger and sees every job; PUMS is
smaller and asks people questions a payroll record cannot answer.

```sql
-- The gender pay gap among full-time year-round workers, by occupation.
SELECT l.label AS occupation,
       round(avgWeightedIf(p.WAGP, p.PWGTP, p.SEX = '1')) AS men,
       round(avgWeightedIf(p.WAGP, p.PWGTP, p.SEX = '2')) AS women
FROM datasets.acs_pums_person p
INNER JOIN datasets.acs_pums_labels l
    ON l.vintage = p.vintage AND l.name = 'SOCP' AND l.is_range = 0 AND l.lo = p.SOCP
WHERE p.vintage = 2024 AND p.period = '1-Year' AND p.WKHP >= 35 AND p.WAGP > 0
GROUP BY occupation HAVING count() > 400 ORDER BY women / men LIMIT 25;
```

More in [`queries/`](queries/): educational attainment with the codes translated, rent burden by
state, how Americans get to work, the languages spoken at home, and the dataset's own record of
its questionnaire changing underneath it.

## Nothing here is a count until you weight it

A row is **one sampled person standing in for `PWGTP` real ones**, and the ACS sample is
deliberately not proportional — small states and small groups are oversampled so that estimates
for them are usable. An unweighted average over this table is an average over the Census Bureau's
sampling design, not over America.

| instead of | use |
|---|---|
| `count()` | `sum(PWGTP)` — or `sum(WGTP)` for housing units |
| `avg(x)` | `avgWeighted(x, PWGTP)` |
| `quantile(0.5)(x)` | `quantileExactWeighted(0.5)(x, PWGTP)` |

The weights are typed `UInt32` rather than nullable integers, both because they are counts that
are never negative or absent and because ClickHouse's weighted aggregates refuse a signed weight.

For a **standard error**, the eighty replicate weights `PWGTP1`–`PWGTP80` are what the Bureau
provides: compute your statistic eighty-one times and combine. Without them a PUMS estimate has
no confidence interval, which is why they are loaded rather than dropped as bulk.

**The replicate weights are signed; the main weight is not.** Successive-difference replication
produces the occasional negative — Alaska's 2017 file has three, the lowest −8 — so `PWGTP1`–`
PWGTP80` and `WGTP1`–`WGTP80` are `Int32`. A loader that types them unsigned fails outright on
those three rows in six thousand; one that clamps them at zero silently corrupts every standard
error computed from them. The monitor asserts both that negatives exist in the replicates and
that none exist in `PWGTP`.

## Never mix the periods, and never stack the 5-year files

`period` is `1-Year` or `5-Year` and they are **different samples of different populations**.

The 5-year files also overlap *each other*: the 2024 file covers 2020–2024 and the 2023 file
covers 2019–2023, so four fifths of their respondents are the same people. Stacking vintages
would multiply the country by five. **Only the newest 5-year file is loaded**, and the monitor
asserts that its weights sum to one year's population rather than five — because 5-year weights
are an annual average, not a five-year total.

## There is no 2020 1-year file

The Census Bureau did not release standard 2020 1-year estimates. Pandemic disruption to data
collection made the sample unrepresentative enough that publishing it would have misled more than
it informed; an "experimental" file was issued separately and is not loaded here.

The gap is real, and the loader skips the year rather than failing on it. The monitor asserts the
gap is still a gap, so that nothing ever quietly fills it with something mislabelled.

## The questionnaire changes, and this does not hide it

Variables are renamed, merged and retired between vintages:

| old | new | from |
|---|---|---|
| `ST` | `STATE` | 2023 |
| `RELP` | `RELSHIPP` | 2019 |
| `JWTR` | `JWTRNS` | 2019 |
| `WKW` | `WKWN` | 2019 |
| `ACCESS` | `ACCESSINET` | 2021 |
| `YBL` | `YRBLT` | 2021 |
| `TYPE` | `TYPEHUGQ` | 2021 |
| `MLPI` + `MLPK` | `MLPIK` | 2021 |
| `MLPH` + `MLPJ` | `MLPHJ` | 2024 |
| `VPS` | `VPSP` | 2024 |

**Only `ST` → `STATE` is reconciled**, into the derived `state` column, because it is a pure
rename with identical codes and it is the key every query needs. Both source columns are kept as
published.

The rest are **not merged**, because the code lists changed along with the names — `RELSHIPP`'s
relationship categories are not `RELP`'s, and `JWTRNS` added means of transport that `JWTR` did
not have. Silently unioning two different code systems into one column produces plausible numbers
that are wrong. `acs_pums_variables` records which vintage has which, and
[`queries/07`](queries/07_schema_drift.sql) lists them.

## The labels are the dataset

PUMS stores almost everything as an opaque one- or two-character code. `acs_pums_labels` is the
Bureau's own data dictionary, parsed: 5,700 codes per vintage with their meanings.

**A range is not an enumeration.** The dictionary uses the same row shape for both — a coded
variable gets one row per value with `lo = hi`, a continuous one like income gets a single row
spanning its whole range. `is_range` tells them apart, so a join on `lo = value` cannot silently
match a bucket boundary and call it a category. Always filter `is_range = 0` when joining codes.

## Why 2017 and not 1996

The Bureau has published PUMS back to 1996 and the files are on the same server. 2017 is where
its **machine-readable data dictionary** starts; before that the dictionaries are PDFs. Typing
three hundred columns a vintage by reading a PDF is how you get a table that is wrong in a way
nobody notices, so the boundary is drawn where the machine-readable description is. The loader
will take earlier vintages if someone supplies the types.

## Loading

```
acs_pums/populate/run.sh       # ~830 zips, 40 GB, 40 M person rows
```

Each unit of work is one (vintage, period, record type, state). The tables are not partitioned, so
a unit is appended rather than swapped: a failed insert undoes its own parts by name and the ledger
is what says whether a unit is in, so an interrupted run resumes from it.
