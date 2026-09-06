-- Join Order Benchmark (IMDb snapshot) table title.
ATTACH TABLE datasets.job_title UUID '87faa874-aae4-5ad5-a392-e87f0ffd145d'
(
    id Int32,
    title String,
    imdb_index Nullable(String),
    kind_id Int32,
    production_year Nullable(Int32),
    imdb_id Nullable(Int32),
    phonetic_code Nullable(String),
    episode_of_id Nullable(Int32),
    season_nr Nullable(Int32),
    episode_nr Nullable(Int32),
    series_years Nullable(String),
    md5sum Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
