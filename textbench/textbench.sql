-- Fifty billion log lines, with a full-text index over every one of them.
--
-- The dataset behind TextBench (https://github.com/ClickHouse/TextBench), a reproducible
-- comparison of ClickHouse and Elasticsearch on full-text search over logs. One day of synthetic
-- OpenTelemetry output - 2025-09-23, midnight to midnight - from the OpenTelemetry demo
-- application, which is a working microservice shop, so the logs have the shape of real ones:
-- services calling each other, retries, timeouts, a long tail of rare messages.
--
--     -- Every log line mentioning a timeout, by service.
--     SELECT ServiceName, count() FROM datasets.textbench
--     WHERE hasToken(Body, 'timeout') GROUP BY ServiceName ORDER BY count() DESC
--
-- IT IS SYNTHETIC, AND THAT IS THE POINT. Nothing here is anyone's production traffic, which is
-- why a log corpus this size can be published at all. It is generated, so do not read the
-- distributions as evidence about real systems - read them as a fixed, repeatable workload that
-- two search engines can be measured against.
--
-- `Body` IS THE INDEXED FIELD, AND THE QUERY SHAPE MATTERS MORE THAN IT LOOKS. Use the token
-- functions against the RAW column:
--
--     hasToken(Body, 'timeout')                                  -- index
--     hasAnyTokens(Body, ['error', 'failed', 'timeout'])         -- index
--     hasAllTokens(Body, ['failed', 'order'])                    -- index
--
-- The index declares `preprocessor = lower(Body)`, which lowercases on the way IN and on the way
-- to a match, so writing `lower(Body)` yourself does the opposite of what it looks like: it
-- hides the column behind a function and the index is not used at all. `EXPLAIN indexes = 1`
-- says `ReadFromTextIndexCount` for the first form and a plain `Filter` over
-- `ReadFromMergeTree` for the second. `like('%timeout%')` is the same trap and reads every byte
-- of fifty billion bodies.
--
-- Phrase and wildcard matching are deliberately outside the benchmark, because Elasticsearch has
-- them and ClickHouse's text index does not.
--
-- THE SORT KEY IS THE BENCHMARK'S, (ServiceName, Timestamp), not ours. Queries that pin a
-- service and a time range prune to a handful of granules; queries that only search text do not
-- prune at all and lean entirely on the index. Both are in the benchmark on purpose.
--
-- THE COLUMN NAMES ARE OpenTelemetry's, in CamelCase, rather than this collection's usual
-- snake_case. They are kept exactly as the benchmark and the OTel exporter write them so that
-- the published queries run against this table unchanged.
--
-- `Timestamp` IS NANOSECONDS and `TimestampTime` is the same instant at millisecond precision -
-- both are in the source Parquet, and the benchmark's own CREATE statement omits the second one.
-- Source: s3://public-pme/text_bench/, 50 files of a billion rows. Apache-2.0.
ATTACH TABLE datasets.textbench UUID 'cb576507-e52e-5cc2-ae49-e5ee43f47698'
(
    Timestamp DateTime64(9, 'UTC') CODEC(Delta, ZSTD(1)),
    TimestampTime DateTime64(3, 'UTC') CODEC(Delta, ZSTD(1)),
    TraceId String CODEC(ZSTD(1)),
    SpanId String CODEC(ZSTD(1)),
    TraceFlags UInt8,
    SeverityText LowCardinality(String) CODEC(ZSTD(1)),
    SeverityNumber UInt8,
    ServiceName LowCardinality(String) CODEC(ZSTD(1)),
    Body String CODEC(ZSTD(1)) COMMENT 'The log message. This is the full-text indexed field.',
    ResourceSchemaUrl LowCardinality(String) CODEC(ZSTD(1)),
    ResourceAttributes Map(LowCardinality(String), String) CODEC(ZSTD(1)),
    ScopeSchemaUrl LowCardinality(String) CODEC(ZSTD(1)),
    ScopeName String CODEC(ZSTD(1)),
    ScopeVersion LowCardinality(String) CODEC(ZSTD(1)),
    ScopeAttributes Map(LowCardinality(String), String) CODEC(ZSTD(1)),
    LogAttributes Map(LowCardinality(String), String) CODEC(ZSTD(1)),
    -- The benchmark's index, verbatim. The preprocessor lowercases both sides of a match, so
    -- the query shape is hasToken(Body, ...) against the raw column - see above.
    INDEX text_idx(Body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lower(Body))
)
ENGINE = MergeTree
-- No PARTITION BY, as everywhere in this collection, and the benchmark does not ask for one
-- either - its own statement declares only a PRIMARY KEY.
ORDER BY (ServiceName, Timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
