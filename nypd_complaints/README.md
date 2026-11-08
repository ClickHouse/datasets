# NYPD complaint data — every reported crime in New York City since 2006

All valid felony, misdemeanor and violation crimes reported to the New York City Police Department since 2006
(about 9 million complaints), with offense classification, location (borough, precinct, coordinates), and
suspect/victim demographics. Combines the historic dataset and the current-year-to-date dataset of NYC Open Data.

- Source: https://data.cityofnewyork.us/Public-Safety/NYPD-Complaint-Data-Historic/qgea-i56i and
  https://data.cityofnewyork.us/Public-Safety/NYPD-Complaint-Data-Current-Year-To-Date-/5uac-w243
- Terms of use: https://www.nyc.gov/home/terms-of-use.page
- Raw CSV exports mirrored at `raw/nypd_complaints/<date>/`
- Updates: weekly full rebuild

## Tables

| Table | Rows | Description |
|---|---|---|
| `nypd_complaints` | 9 M | One row per complaint; dates before 1970 are stored as DateTime64 in New York time |

## Example queries

See [`queries/`](queries/).
