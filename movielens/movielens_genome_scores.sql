-- The tag genome: for every (film, genome tag) pair, how strongly the tag applies, 0 to 1.
--
-- Not users' tags but a model's prediction from them, from ratings and from reviews
-- (Vig, Sen and Riedl, 2012), computed for films with enough data - and dense: every scored
-- film has a score for all 1,128 tags. ml-32m ships no genome; ml-20m, ml-25m and ml-latest do.
--
--     -- The films that are most 'dystopia'.
--     SELECT m.title, s.relevance
--     FROM datasets.movielens_genome_scores AS s
--     INNER JOIN datasets.movielens_genome_tags AS t USING (release, tag_id)
--     INNER JOIN datasets.movielens_movies AS m USING (release, movie_id)
--     WHERE release = 'ml-25m' AND t.tag = 'dystopia'
--     ORDER BY s.relevance DESC LIMIT 10
ATTACH TABLE datasets.movielens_genome_scores UUID 'af626e84-b2dc-5c95-b121-5da7fcc1433b'
(
    release LowCardinality(String),
    movie_id UInt32,
    tag_id UInt16,
    relevance Float32
)
ENGINE = MergeTree
ORDER BY (release, movie_id, tag_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
