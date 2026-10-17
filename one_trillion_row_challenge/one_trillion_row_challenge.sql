-- The One Trillion Row Challenge dataset: 1,000,000,000,000 temperature measurements.
--
-- Coiled took Gunnar Morling's billion-row challenge and multiplied it by a thousand, to ask the
-- question the original could not: what happens when the data no longer fits on one machine, or in
-- memory, or in an afternoon. Same schema, same stations, same distribution - a trillion rows of
-- `station, temperature`, and the same min/mean/max per station at the end of it.
--
--     SELECT station, min(temperature), round(avg(temperature), 1), max(temperature)
--     FROM datasets.one_trillion_row_challenge GROUP BY station ORDER BY station
--
-- THIS IS GENERATED, NOT IMPORTED, and the README says why at length. Coiled's copy lives in
-- s3://coiled-datasets-rp/1trc - 100,000 Parquet files of ten million rows each - and that bucket
-- is requester-pays, so reading it needs AWS credentials and costs the reader the egress on a few
-- terabytes. The data itself is a random sample of weather stations with normally distributed
-- temperatures, which is to say: it is the 1BRC generator run a thousand times longer. Generating
-- it here produces a different random draw of the same distribution, exactly as two people running
-- CreateMeasurements.java get different files and the same dataset.
--
-- The schema is the billion-row one, chosen the same way and for the same measured reasons - see
-- one_billion_row_challenge.sql for the seven-way comparison that picked Decimal32(1) with
-- CODEC(T64, ZSTD(1)). At 1.23 bytes a row that is about 1.2 TB for a trillion of them.
ATTACH TABLE datasets.one_trillion_row_challenge UUID '3f241bd4-6eba-50d8-9949-6c6cd4c044c2'
(
    station LowCardinality(String),             -- one of 413; see the stations table
    temperature Decimal32(1) CODEC(T64, ZSTD(1))   -- degrees Celsius, exactly one fractional digit
)
ENGINE = MergeTree
-- PARTITION BY the station's first letter, unlike the billion-row table which has no partitioning
-- at all. Nothing about the data wants partitioning - a row is a station and a number - but a
-- trillion rows in one partition is a single merge tree that every background merge has to walk,
-- and the load runs for days. Twenty-odd partitions keyed on something constant per row make the
-- merges independent and let a generation run that goes wrong be undone in pieces. It costs a
-- partition key that no query will ever filter on, which is the cheapest thing here.
PARTITION BY substring(station, 1, 1)
ORDER BY station
SETTINGS disk = 'datasets';
