-- The sample databases MongoDB ships with Atlas, as one table of JSON documents. They are small
-- teaching datasets - Airbnb listings, a movie catalogue, bank transactions, shipwrecks, weather
-- readings - and they are here in their original shape, extended JSON and all.
ATTACH TABLE datasets.mongodb_samples UUID '4e8308f2-ce72-5656-887a-9a7f3c223479'
(
    database LowCardinality(String),   -- sample_airbnb, sample_mflix, sample_training, ...
    collection LowCardinality(String), -- listingsAndReviews, movies, transactions, ...
    data JSON
)
ENGINE = MergeTree
ORDER BY (database, collection)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
