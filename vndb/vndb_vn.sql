-- Visual novels: original language, rating and vote count, length and play-time votes, development
-- status, aliases and description.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn UUID 'bbd0faac-5156-5525-8b63-fd96768218e8'
(
    `id` String,
    `image` Nullable(String),
    `c_image` Nullable(String),
    `olang` LowCardinality(String),
    `c_votecount` Int32,
    `c_rating` Nullable(Int16),
    `c_average` Nullable(Int16),
    `c_length` Nullable(Int16),
    `c_lengthnum` Int16,
    `length` Int16,
    `devstatus` Int16,
    `alias` String,
    `description` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
