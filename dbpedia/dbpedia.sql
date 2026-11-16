-- 1 million Wikipedia/DBpedia articles with OpenAI text-embedding-3-large (1536-dim)
-- embeddings, stored twice: as the array with an HNSW index over it, and as a QBit.
--
-- The two answer the same question from opposite directions. `vector` with the
-- vector_similarity index is approximate nearest neighbour search - an index picks which
-- vectors to look at and the distance is then exact. `vector_qbit` is a brute-force scan
-- where the distance is approximate: QBit stores a vector bit plane by bit plane rather than
-- element by element, so asking for `p` bits reads `p` planes and skips the rest, and the
-- precision is chosen per query rather than when the table was written.
--
-- `vector_qbit` is not the raw embedding. It is the recipe from
-- https://presentations.clickhouse.com/2026-embeddings/ :
--
--   randomHadamardTransform(vector, 1)      a norm-preserving random rotation, seed 1
--   * sqrt(1536), ::Array(BFloat16)         scale a unit vector to a coordinate stddev of 1
--   quantizeBFloat16ToInt8                  Lloyd-Max codes for a Gaussian coordinate
--
-- The rotation is the part that is easy to leave out and should not be. It spreads the
-- information evenly over the coordinates, which is what makes both low bit depths and
-- truncated dimensions behave: the first 256 of 1536 rotated dimensions are a
-- Johnson-Lindenstrauss projection, where the first 256 raw ones are just the first 256.
-- Measured on 20,000 of these articles, recall@10 against exact cosine: at 1 bit, 87.5%
-- unrotated against 91.0% rotated; at 2 bits, 92.5% against 95.0%. The gain is real but
-- small here, because text-embedding-3-large is already close to isotropic - the mean
-- coordinate is 0.00006 and the scaled standard deviation 0.91.
--
-- A query has to apply the same rotation to its probe, with the same seed. The stride of 256
-- puts each group of 256 dimensions in its own set of streams, so a query can read the first
-- N dimensions and no more.
--
-- Measured over the million rows: `vector` is 5.73 GiB on disk and `vector_qbit` 1.43 GiB,
-- four times smaller, and a brute-force scan of all of it at four precisions at once takes
-- about fourteen seconds.
--
-- The stride is not free on object storage. Six groups of eight bit planes is 48 streams
-- where an unstrided QBit would be 8, and each stream is a file: a part of this table holds
-- about 120 of them, and on a plain_rewritable disk every one is a path-map entry to rewrite.
-- Swapping the staging table in took 75 minutes for 16 parts, against a few minutes before
-- the column existed. File count, not bytes, is what costs here.
ATTACH TABLE datasets.dbpedia UUID '8380e2b2-9193-5c21-a3a8-4c02977ca352'
(
    id String,
    title String,
    text String,
    vector Array(Float32) CODEC(NONE),
    vector_qbit QBit(Int8, 1536, 256) COMMENT 'The same embedding rotated with randomHadamardTransform(v, 1), scaled by sqrt(1536) and quantised to Int8. Search it with cosineDistanceTransposedQuantized(vector_qbit, probe, bits, dims)',
    INDEX vector_index vector TYPE vector_similarity('hnsw', 'cosineDistance', 1536, 'bf16', 64, 512),

    -- Full-text search over `text`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(text, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
