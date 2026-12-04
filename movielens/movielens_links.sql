-- Each film's ids on IMDb and on The Movie Database, for the releases that ship links.csv
-- (ml-20m and after).
--
--     SELECT m.title, 'https://www.imdb.com/title/tt' || leftPad(toString(l.imdb_id), 7, '0') AS imdb
--     FROM datasets.movielens_movies AS m
--     INNER JOIN datasets.movielens_links AS l USING (release, movie_id)
--     WHERE release = 'ml-32m' AND movie_id = 1
--
-- `imdb_id` is the number of an IMDb 'tt' id. The source zero-pads it to seven digits
-- ('0114709'); this table keeps the number, so pad it back to build a URL. `tmdb_id` is NULL
-- where the release has none.
ATTACH TABLE datasets.movielens_links UUID 'dcb60ab5-34f4-514c-9207-b75908778c2b'
(
    release LowCardinality(String),
    movie_id UInt32,
    imdb_id UInt32 COMMENT 'IMDb tt number; pad to seven digits for a URL',
    tmdb_id Nullable(UInt32) COMMENT 'themoviedb.org id; NULL where the release has none'
)
ENGINE = MergeTree
ORDER BY (release, movie_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
