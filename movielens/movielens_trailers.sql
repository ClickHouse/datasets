-- A YouTube trailer for 25,623 of ml-20m's 27,278 films: GroupLens's ml-20m-youtube, published
-- in May 2018 beside the release it belongs to.
--
--     SELECT m.title, 'https://www.youtube.com/watch?v=' || t.youtube_id AS trailer
--     FROM datasets.movielens_trailers AS t
--     INNER JOIN datasets.movielens_movies AS m ON m.movie_id = t.movie_id AND m.release = 'ml-20m'
--     LIMIT 10
--
-- The movie ids are ml-20m's, which every release from ml-1m on shares. One film per row, and
-- 38 trailers serve two films each. One id in the source has a trailing slash
-- ('XEH06oFfJSY/', The Man Who Captured Eichmann); it is stripped here. Many of the videos have
-- been taken down since 2018 - the link is what GroupLens recorded, not a promise.
ATTACH TABLE datasets.movielens_trailers UUID '9025bb40-f388-5e24-9969-8b5aa32475fb'
(
    movie_id UInt32,
    youtube_id String COMMENT 'The v= parameter of a YouTube watch URL',
    title String COMMENT 'The title as ml-20m-youtube gives it'
)
ENGINE = MergeTree
ORDER BY movie_id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
