-- The One Billion Row Challenge dataset: 1,000,000,000 temperature measurements.
--
-- Gunnar Morling's 1BRC asked how fast Java could compute the min, mean and max temperature per
-- station over a billion rows of `station;temperature` text. The answer went from 290 seconds to
-- under two, and the challenge became the standard toy benchmark for anything that reads a lot of
-- rows quickly.
--
-- Measured here: 37 seconds, reading the whole billion rows out of object storage on a machine
-- running six other backfills. That is a number about R2 and about contention, not about
-- ClickHouse - the published single-node figures on local NVMe are around a second - and it is
-- quoted because it is what this table actually does rather than what the engine can do.
--
--     -- The challenge itself.
--     SELECT station, min(temperature), round(avg(temperature), 1), max(temperature)
--     FROM datasets.one_billion_row_challenge GROUP BY station ORDER BY station
--
-- NOT STORED AS THE ORIGINAL TEXT, on purpose. 1BRC ships a generator rather than a file, and the
-- file it generates is 13 GB of `Hamburg;12.0` lines whose only interesting property is that it is
-- slow to parse. Preserving that would mean preserving the parsing problem rather than the data.
-- What is kept is the measurement.
--
-- `temperature` is Decimal32(1) with CODEC(T64, ZSTD(1)), which is both the natural type - the
-- challenge is defined on one fractional digit and asks for its answer rounded to one - and,
-- measured, the smallest. Over 50 million rows on this machine:
--
--     Decimal32(1)  T64, ZSTD(1)   58.61 MiB   1.229 bytes/row
--     Int16         T64, ZSTD(1)   58.46 MiB   1.226 bytes/row
--     Int16         ZSTD(1)        66.14 MiB   1.387 bytes/row
--     Decimal32(1)  default        73.66 MiB   1.545 bytes/row
--     Decimal32(1)  ZSTD(1)        74.28 MiB   1.558 bytes/row
--     Float32       default        88.47 MiB   1.855 bytes/row
--     Int16         default        94.62 MiB   1.984 bytes/row
--
-- Two things in that table. T64 is worth 20% over the default on its own, because the values are
-- tenths of a degree in a band a few thousand wide and T64 transposes away the bits that never
-- change. And once it has, the four-byte Decimal32 and the two-byte Int16 land within 0.25% of
-- each other - the width stops mattering when the codec is reading the actual entropy rather than
-- the representation. So there is no reason to store tenths in an Int16 and make every query
-- divide by ten: the natural type is also the small one.
ATTACH TABLE datasets.one_billion_row_challenge UUID 'df394749-4221-5ee7-b8d3-b8833822a881'
(
    station LowCardinality(String),             -- one of 413; see the stations table
    temperature Decimal32(1) CODEC(T64, ZSTD(1))   -- degrees Celsius, exactly one fractional digit
)
ENGINE = MergeTree
-- ORDER BY station, not tuple(). The challenge groups by station and nothing else, and sorting on
-- it collapses the LowCardinality column to almost nothing while letting a single-station query be
-- a seek. There is no second dimension to trade away: a row is a station and a number.
ORDER BY station
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
