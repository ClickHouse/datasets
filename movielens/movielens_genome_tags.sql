-- The tag genome's vocabulary: 1,128 tags, the same in every release that has a genome
-- (ml-20m, ml-25m, ml-latest).
--
--     SELECT * FROM datasets.movielens_genome_tags WHERE release = 'ml-25m' LIMIT 10
ATTACH TABLE datasets.movielens_genome_tags UUID '77922804-f63f-5cfa-8830-c3d918b9f26e'
(
    release LowCardinality(String),
    tag_id UInt16,
    tag String
)
ENGINE = MergeTree
ORDER BY (release, tag_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
