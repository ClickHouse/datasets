-- Join Order Benchmark (IMDb snapshot) table aka_title.
ATTACH TABLE datasets.job_aka_title UUID '96a42745-c2d9-5712-a156-2954e75757d6'
(
    id Int32,
    movie_id Int32,
    title String,
    imdb_index Nullable(String),
    kind_id Int32,
    production_year Nullable(Int32),
    phonetic_code Nullable(String),
    episode_of_id Nullable(Int32),
    season_nr Nullable(Int32),
    episode_nr Nullable(Int32),
    note Nullable(String),
    md5sum Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
