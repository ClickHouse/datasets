-- The films of every MovieLens release, one row per (release, movie_id).
--
--     SELECT year, count() FROM datasets.movielens_movies
--     WHERE release = 'ml-32m' AND year IS NOT NULL GROUP BY year ORDER BY year
--
-- `title` is exactly what the release has, year and all: 'Toy Story (1995)'. `name` and `year`
-- are that title split at its final parenthesised year, which is the MovieLens convention:
-- 'Toy Story' and 1995. Titles without one - and there are some, mostly in the later releases,
-- such as series entered with no date - have `year` NULL and `name` equal to `title`. A range
-- such as '(2007-2013)' gives its first year.
--
-- Titles follow IMDb's old library style, so a leading article moves to the end: 'Matrix, The
-- (1999)'. Alternative titles are kept in parentheses: 'Seven (a.k.a. Se7en) (1995)'.
--
-- `genres` is the release's own genre list. The vocabulary changed: ml-100k and ml-1m say
-- "Children's", later releases 'Children'; IMAX arrives with ml-10m. A film with
-- '(no genres listed)' has an empty array.
ATTACH TABLE datasets.movielens_movies UUID 'ce6e83aa-c5df-58e4-a1ef-10a3fbfa9236'
(
    release LowCardinality(String),
    movie_id UInt32,
    title String COMMENT 'As the release has it, including the year in parentheses',
    name String COMMENT 'The title without its final parenthesised year',
    year Nullable(UInt16) COMMENT 'The year in the title; NULL if it has none',
    genres Array(LowCardinality(String)),
    -- ml-100k only: the two date columns and the IMDb search link that u.item carries.
    release_date Nullable(Date) COMMENT 'ml-100k only: the release date u.item gives',
    imdb_url String COMMENT 'ml-100k only: the IMDb title search link u.item gives'
)
ENGINE = MergeTree
ORDER BY (release, movie_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
