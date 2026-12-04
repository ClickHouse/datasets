-- MovieLens tag applications: a user attaching a free-text tag to a film, every release that
-- has them (ml-10m and everything after; ml-100k and ml-1m have none).
--
--     SELECT tag, count() AS uses FROM datasets.movielens_tags
--     WHERE release = 'ml-32m' GROUP BY tag ORDER BY uses DESC LIMIT 20
--
-- The text is as the user typed it - case, spelling and all, so 'sci-fi', 'Sci-Fi' and 'scifi'
-- are three tags. A few hundred tags in every release from ml-10m on were encoded twice before
-- GroupLens received them - 'GarcÃ­a MÃ¡rquez' for 'García Márquez', 581 of them in ml-20m -
-- and later releases carry them on rather than repairing them. They are kept as the source
-- has them; titles have none.
ATTACH TABLE datasets.movielens_tags UUID 'c36e1f35-d953-553b-bf47-16f6b153d23d'
(
    release LowCardinality(String),
    user_id UInt32 COMMENT 'The same anonymised id as in movielens_ratings of the same release',
    movie_id UInt32,
    tag String,
    timestamp DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY (release, movie_id, user_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
