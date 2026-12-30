# COVID-19 Open Data — daily cases, deaths and tests for every country and region

The epidemiology table of Google's [COVID-19 Open Data](https://github.com/GoogleCloudPlatform/covid-19-open-data):
daily new and cumulative confirmed cases, deaths, recoveries and tests for about 22 thousand location
keys (countries, regions, counties), from January 2020 until the dataset was discontinued on 2022-09-15.

- Source: https://storage.googleapis.com/covid19-open-data/v3/epidemiology.csv (CC BY 4.0)
- Raw CSV mirrored at `raw/covid19/epidemiology.csv`
- Updates: none (the upstream dataset is frozen)

## Tables

| Table | Rows | Description |
|---|---|---|
| `covid19` | 12.5 M | One row per location key and day |

Location keys are hierarchical: `US` is the country, `US_DC` a state, `US_CA_06037` a county.
Summing over all keys double counts; filter on `length(location_key) = 2` for countries.

## Example queries

See [`queries/`](queries/) for charts (waves by country and state, deaths per 100 cases, test positivity,
reporting by weekday) and window functions: moving averages, last value per group, day-over-day change.

The daily counts include corrections: some locations have negative values, and some report a backlog on one day.
