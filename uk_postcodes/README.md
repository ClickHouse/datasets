# UK postcodes — the ONS Postcode Directory

Every UK postcode ever issued, 2.73 million of them, each with a latitude and longitude and
tagged with the forty-odd administrative and statistical geographies the UK slices itself into:
local authority, ward, parliamentary constituency, health board, travel-to-work area, census
output area, index of multiple deprivation.

This is the table that makes [`uk_price_paid`](../uk_price_paid/) mappable — that dataset has
postcodes and no coordinates.

- Source: [ONS Open Geography Portal](https://geoportal.statistics.gov.uk/) — one 254 MB zip,
  no credentials
- Coverage: the whole UK plus the Channel Islands and Isle of Man; **August 2026** release
- Updates: checked monthly; ONS publishes in February, May, August and November
- License: [Open Government Licence v3](https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/).
  Contains OS data © Crown copyright and database right; Royal Mail data © Royal Mail copyright
  and database right; National Statistics data © Crown copyright and database right.

## Tables

| Table | Rows | Description |
|---|---|---|
| `uk_postcodes` | 2,729,090 | one postcode: coordinates, dates, and every geography it falls in |

## A third of these postcodes no longer exist

918,726 of the 2.73 million carry a `terminated` date. Postcodes are retired when streets are
redeveloped or delivery rounds reorganised, and they are kept here **on purpose**: a 1998 house
sale happened at a 1998 postcode, and joining historical records against only current postcodes
silently drops the older half of them.

- "where can post be delivered today" → `WHERE terminated IS NULL` (1,810,364 postcodes)
- joining historical records → no filter at all

Taking all 2.73 million as current overstates the UK by half.

## 24,265 postcodes have no location, and the source spells that `99.999999`

ONS writes latitude `99.999999` and longitude `0.0` for a postcode with no grid reference —
which is a real coordinate near the North Pole as far as any map is concerned. Those are `NULL`
here, and `grid_quality` (the source's own flag, 1 best and 9 "no grid reference") says why. The
monitor asserts that the two agree exactly, so the sentinel cannot come back unnoticed.

Every postcode in the Channel Islands and the Isle of Man is unlocated — ONS has the postcodes
but not the grid references.

## The column names upstream change every release

This is the awkward part of ONSPD and the reason the loader is built the way it is. ONS puts the
vintage of each boundary set into its column name, so between **May 2026 and August 2026 seven
columns were renamed** — `lad25cd`→`lad26cd`, `wd25cd`→`wd26cd`, `cty25cd`→`cty26cd`,
`ctry25cd`, `parncp25cd`, `rgn25cd` likewise — and two new ones appeared, taking the file from
53 columns to 55.

A loader naming its source columns would break every quarter, and `CSVWithNames` matches by
name: a name that does not match is not an error, it is an empty column. So nothing in the
loader names a source column. Each stable column of the table carries a regex, and the header of
the actual file is resolved against it at load time:

```
local_authority_code|1|^lad[0-9]*cd$
```

A required pattern matching nothing fails the load; a pattern matching *two* columns always
fails, because an ambiguous pattern would silently pick the wrong one; source columns matching
no pattern are logged. Verified against both the May and August 2026 headers — 53 and 55 source
columns, resolving to the same stable names.

Where a year is genuinely meaningful it is kept. The 2001, 2011 and 2021 output areas, LSOAs and
MSOAs are **different partitions of the country** that coexist in the same file, and
`imd_rank_2020` and `imd_rank_2025` are built on different methodologies. Those are not
interchangeable and are not a time series.

## `*99999999` means "not applicable"

`S99999999`, `E99999999`, `W99999999` and `N99999999` are not codes to join on — the leading
letter is the nation. A Scottish postcode carries `S99999999` for the England-only geographies,
which is information, so they are kept as published rather than blanked.

## Loading

```
uk_postcodes/populate/run.sh                    # ~2 minutes
ONSPD_ITEM=<arcgis id> uk_postcodes/populate/run.sh   # a specific release
```

The current release is resolved from the ONS portal's search API rather than hardcoded, because
the download item id is new every quarter. The table is replaced whole and the swap only happens
if the result is not short. `release` is a column on every row, so the vintage is visible in
every query and the update script can tell whether there is anything to do.

## See also

- [`uk_price_paid`](../uk_price_paid/) — house sales by postcode;
  [`queries/03`](queries/03_mapping_house_prices.sql) is the join
- [`geonames`](../geonames/) — named places worldwide;
  [`queries/06`](queries/06_postcodes_and_places.sql) puts the two in the same bounding box
