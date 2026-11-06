-- Every constructor, with career totals. A constructor is the chassis builder, which is not
-- the same as the entrant or the engine supplier.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_constructors UUID 'ee383c01-5ded-5bd1-9c37-f5180de3b057'
(
    id String,
    name String,
    full_name String,
    country_id String,
    best_championship_position Nullable(UInt8),
    best_starting_grid_position Nullable(UInt8),
    best_race_result Nullable(UInt8),
    best_sprint_race_result Nullable(UInt8),
    total_championship_wins UInt8,
    total_race_entries UInt16,
    total_race_starts UInt16,
    total_race_wins UInt8,
    total1_and2_finishes UInt8,
    total_race_laps UInt32,
    total_podiums UInt16,
    total_podium_races UInt16,
    total_points Float64,
    total_championship_points Float64,
    total_pole_positions UInt8,
    total_fastest_laps UInt16,
    total_sprint_race_starts UInt8,
    total_sprint_race_wins UInt8
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
