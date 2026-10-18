-- Installed generating capacity per country and technology, yearly and monthly.
--
-- The denominator for everything in energy_charts: 60 GW of German solar generating 30 GW at noon
-- is a different statement from 30 GW generating 30 GW, and this is the table that says which.
--
-- THE TIMESTAMP IS THE END OF THE PERIOD. Every other table here labels an interval by its start.
-- This one does not, and the source says so: the value against 2024 is the capacity installed at
-- the *end* of 2024. `period` is the first day of the labelled year or month, so that it sorts and
-- joins, but the value belongs to the period's end.
--
-- IT RUNS INTO THE FUTURE, ON PURPOSE. Germany's series reach 2030 because several of them -
-- `wind_onshore_planned_eeg_2023`, `solar_planned_eeg_2023`, `wind_offshore_planned_windseeg` -
-- are statutory expansion targets rather than measurements. They are kept because the gap between
-- a target and the build-out beside it is the interesting part, and they are named `_planned_` so
-- that nothing mistakes one for the other.
--
-- THREE UNITS. GW for capacity, GWh for battery storage capacity (the one series measuring energy
-- rather than power), and MW for the monthly installation and decommissioning figures. `unit` is
-- per row and carries the answer.
ATTACH TABLE datasets.energy_charts_installed UUID '771dd2d6-b4f0-5107-a4a6-377af7f6c40e'
(
    country LowCardinality(String),
    time_step LowCardinality(String),           -- 'yearly' or 'monthly'
    period Date,                                -- first day of the labelled year/month; value is its END
    series LowCardinality(String),              -- nuclear, solar_ac, wind_onshore, battery_storage_capacity, …
    unit LowCardinality(String),                -- GW, GWh or MW
    value Float64
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (country, time_step, series, period)
SETTINGS disk = 'energy_charts', refresh_parts_interval = 21600;
