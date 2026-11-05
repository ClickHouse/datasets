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
-- This is generated, not imported, and the README says why at length. Coiled's copy lives in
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
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
ORDER BY station
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
