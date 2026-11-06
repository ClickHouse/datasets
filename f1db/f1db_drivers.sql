-- Everyone who has entered a world-championship race, with the career totals f1db keeps
-- up to date. 920 of them.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_drivers UUID '77c9890a-231d-5f62-847f-5dd9c6e09543'
(
    id String,
    name String,
    first_name String,
    last_name String,
    full_name String,
    abbreviation String,
    permanent_number Nullable(UInt8),
    gender LowCardinality(String),
    date_of_birth Date,
    date_of_death Nullable(Date),
    place_of_birth String,
    country_of_birth_country_id LowCardinality(String),
    nationality_country_id LowCardinality(String),
    second_nationality_country_id Nullable(String),
    best_championship_position Nullable(UInt8),
    best_starting_grid_position Nullable(UInt8),
    best_race_result Nullable(UInt8),
    best_sprint_race_result Nullable(UInt8),
    total_championship_wins UInt8,
    total_race_entries UInt16,
    total_race_starts UInt16,
    total_race_wins UInt8,
    total_race_laps UInt16,
    total_podiums UInt8,
    total_points Float64,
    total_championship_points Float64,
    total_pole_positions UInt8,
    total_fastest_laps UInt8,
    total_sprint_race_starts UInt8,
    total_sprint_race_wins UInt8,
    total_driver_of_the_day UInt8,
    total_grand_slams UInt8
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
