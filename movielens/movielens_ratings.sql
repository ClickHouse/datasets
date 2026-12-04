-- MovieLens ratings, every release GroupLens publishes, in one table.
--
-- `release` is the archive the row came from - 'ml-100k', 'ml-1m', 'ml-10m', 'ml-20m',
-- 'ml-25m', 'ml-32m', 'ml-latest', 'ml-latest-small' - and it leads the sort key, so every
-- query should name one. The releases overlap heavily: they are successive samples of the same
-- MovieLens service, and one person's rating of one film can appear in five of them. Counting
-- across releases counts the same rating several times.
--
--     SELECT release, count() AS ratings, uniqExact(user_id) AS users, round(avg(rating), 3) AS mean
--     FROM datasets.movielens_ratings GROUP BY release ORDER BY ratings
--
-- User ids are per release: GroupLens anonymised each sample separately, so user 1 of ml-1m
-- and user 1 of ml-32m are unrelated people. Movie ids are shared by every release from ml-1m
-- on (Toy Story is 1 throughout); ml-100k numbers its 1,682 films on its own.
--
-- Ratings are whole stars, 1 to 5, in ml-100k and ml-1m; half stars, 0.5 to 5, from ml-10m on.
ATTACH TABLE datasets.movielens_ratings UUID 'd88108f7-5e91-53ed-a7e5-8dd154930b87'
(
    release LowCardinality(String) COMMENT 'The GroupLens archive, e.g. ml-32m',
    user_id UInt32 COMMENT 'Anonymised per release; not comparable between releases',
    movie_id UInt32,
    rating Float32 COMMENT '1 to 5 in whole stars for ml-100k and ml-1m, 0.5 to 5 in half stars after',
    timestamp DateTime('UTC'),
    -- ml-100k ships seven fixed train/test splits of its ratings - u1 to u5 for five-fold cross
    -- validation, ua and ub with exactly ten test ratings per user - and published results
    -- quote them by name. This lists every split file the rating appears in, e.g.
    -- ['u1.base', 'u2.base', 'u3.test', 'u4.base', 'u5.base', 'ua.base', 'ub.base'].
    -- Empty for every other release.
    splits Array(LowCardinality(String)) COMMENT 'ml-100k only: the u1..u5, ua, ub split files holding this rating'
)
ENGINE = MergeTree
ORDER BY (release, user_id, movie_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
