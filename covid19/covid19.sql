-- COVID-19 Open Data (Google): daily epidemiology per location key, 2020-01 .. 2022-09.
ATTACH TABLE datasets.covid19 UUID '6d45a922-e2f1-50a5-abf4-af97e60fa6f3'
(
    date Date,
    location_key LowCardinality(String),
    new_confirmed Int32,
    new_deceased Int32,
    new_recovered Int32,
    new_tested Int32,
    cumulative_confirmed Int32,
    cumulative_deceased Int32,
    cumulative_recovered Int32,
    cumulative_tested Int32
)
ENGINE = MergeTree
ORDER BY (location_key, date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
